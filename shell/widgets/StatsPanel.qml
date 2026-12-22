pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "WidgetGeometry.js" as Geometry

PanelWindow {
    id: root

    readonly property string dockEdge: DockConfig.edgeOn(root.screen)
    readonly property int dockThickness: dockEdge ? Math.round(DockConfig.effectiveIconSize * 1.9) + 8 : 0
    readonly property var reserves: Geometry.insets(width, height, BarConfig.edgeOn(root.screen),
        BarConfig.panelThickness, dockEdge, dockThickness)
    readonly property int topReserve: reserves.top
    readonly property int bottomReserve: reserves.bottom
    readonly property int leftReserve: reserves.left
    readonly property int rightReserve: reserves.right
    readonly property real snapRadius: 12

    readonly property bool graphMode: WidgetConfig.statsMode === "graph"
    readonly property bool minimal: WidgetConfig.statsMode === "minimal"
    readonly property bool minimalRight: {
        var p = WidgetConfig.statsPosition
        if (p === "custom") return WidgetConfig.statsX > 0.5
        return p === "top-right" || p === "bottom-right"
    }
    readonly property bool column: WidgetConfig.statsOrientation === "column"
    readonly property string cpuName: I18n.t("Процессор", "Processor")
    readonly property string ramName: I18n.t("Память", "Memory")
    // The first /proc/stat reading establishes a baseline, not a usage sample.
    // Never draw the sampler's initial zero as a measured idle/spike transition.
    readonly property var cpuTrace: {
        const history = SystemStats.cpuHistory
        return history.length < SystemStats.historyLimit || SystemStats.sampleCount <= SystemStats.historyLimit
            ? history.slice(1) : history
    }
    readonly property real cpuReading: cpuTrace.length ? SystemStats.cpuUsage : -1
    readonly property real ramReading: SystemStats.ramTotalMb > 0 ? SystemStats.ramUsage : -1
    readonly property string cpuDetail: {
        if (cpuReading < 0) return ""
        const recent = cpuTrace.slice(-30)
        const average = Math.round(recent.reduce((sum, n) => sum + n, 0) / recent.length)
        return I18n.t("Сред. ", "Avg. ") + average + " %"
    }
    // /proc/meminfo is reported in KiB; SystemStats exposes it divided by 1024 (MiB).
    function capacityText(usedMiB, totalMiB) {
        if (totalMiB <= 0) return ""
        const locale = Qt.locale(I18n.english ? "en_US" : "ru_RU")
        const gib = mib => (mib / 1024).toLocaleString(locale, "f", 1)
        return gib(usedMiB) + " / " + gib(totalMiB) + I18n.t(" ГиБ", " GiB")
    }
    readonly property string ramDetail: capacityText(SystemStats.ramUsedMb, SystemStats.ramTotalMb)

    FontMetrics { id: smallType; font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale) }
    FontMetrics { id: labelType; font.family: FontConfig.family; font.pixelSize: Math.round(14 * FontConfig.scale); font.weight: Font.Medium }
    FontMetrics { id: numberType; font.family: FontConfig.family; font.pixelSize: Math.round(36 * FontConfig.scale); font.weight: Font.DemiBold }
    // Fit the selected typeface and its largest capacity string, not today's
    // usage. A changing number must not shift a right-anchored desktop widget.
    readonly property int cardWidth: Math.ceil(Math.max((minimal ? 132 : graphMode ? 158 : 148) * FontConfig.scale,
        smallType.advanceWidth(capacityText(SystemStats.ramTotalMb, SystemStats.ramTotalMb)) + 2,
        labelType.advanceWidth(cpuName), labelType.advanceWidth(ramName)))
    readonly property int cardHeight: Math.ceil(numberType.height + labelType.height + smallType.height
        + (graphMode ? 48 : 7) * FontConfig.scale)
    readonly property int gap: Math.round((column ? 20 : 28) * FontConfig.scale)
    readonly property int pad: 16
    readonly property int gridWidth: column ? cardWidth : 2 * cardWidth + gap
    readonly property int gridHeight: column ? 2 * cardHeight + gap : cardHeight
    readonly property int baseSurfaceWidth: root.gridWidth + root.pad * 2
    readonly property int baseSurfaceHeight: root.gridHeight + root.pad * 2
    readonly property real maxFitScale: Geometry.fit(width, height, baseSurfaceWidth, baseSurfaceHeight, reserves)
    readonly property real effectiveScale: Math.min(WidgetConfig.statsScale, root.maxFitScale)
    readonly property int surfaceWidth: root.baseSurfaceWidth * root.effectiveScale
    readonly property int surfaceHeight: root.baseSurfaceHeight * root.effectiveScale

    property bool dragging: false
    property real dragMouseX: 0
    property real dragMouseY: 0
    property real dragOriginX: 0
    property real dragOriginY: 0
    property bool resizing: false
    property string resizeCorner: ""
    property real resizeStartScale: 1
    property real resizeStartX: 0
    property real resizeStartY: 0

    function snapTo(value, target) {
        return Math.abs(value - target) <= root.snapRadius ? target : value
    }
    function clampTo(value, min, max) {
        return Math.max(min, Math.min(Math.max(min, max), value))
    }
    function resolveX() {
        var x = WidgetConfig.statsPosition === "custom"
            ? WidgetConfig.statsX * root.width
            : (WidgetConfig.statsPosition === "top-left" || WidgetConfig.statsPosition === "bottom-left"
               ? root.leftReserve : root.width - root.rightReserve - root.surfaceWidth)
        x = root.snapTo(x, root.leftReserve)
        x = root.snapTo(x, root.width - root.rightReserve - root.surfaceWidth)
        return root.clampTo(x, root.leftReserve, root.width - root.rightReserve - root.surfaceWidth)
    }
    function resolveY() {
        var y = WidgetConfig.statsPosition === "custom"
            ? WidgetConfig.statsY * root.height
            : (WidgetConfig.statsPosition === "top-left" || WidgetConfig.statsPosition === "top-right"
               ? root.topReserve : root.height - root.bottomReserve - root.surfaceHeight)
        y = root.snapTo(y, root.topReserve)
        y = root.snapTo(y, root.height - root.bottomReserve - root.surfaceHeight)
        return root.clampTo(y, root.topReserve, root.height - root.bottomReserve - root.surfaceHeight)
    }

    function beginDrag(mx, my) {
        root.dragging = true
        root.dragMouseX = mx
        root.dragMouseY = my
        root.dragOriginX = surface.x
        root.dragOriginY = surface.y
    }
    function moveDrag(mx, my) {
        if (!root.dragging || root.width <= 0 || root.height <= 0) return
        var x = root.dragOriginX + mx - root.dragMouseX
        var y = root.dragOriginY + my - root.dragMouseY
        x = root.clampTo(root.snapTo(root.snapTo(x, root.leftReserve),
                                    root.width - root.rightReserve - root.surfaceWidth),
                         root.leftReserve, root.width - root.rightReserve - root.surfaceWidth)
        y = root.clampTo(root.snapTo(root.snapTo(y, root.topReserve),
                                    root.height - root.bottomReserve - root.surfaceHeight),
                         root.topReserve, root.height - root.bottomReserve - root.surfaceHeight)
        WidgetConfig.previewCustomPosition("stats", x / root.width, y / root.height)
    }
    function endDrag() {
        if (!root.dragging) return
        root.dragging = false
        WidgetConfig.setCustomPosition("stats", WidgetConfig.statsX, WidgetConfig.statsY)
    }

    function beginResize(corner, mx, my) {
        root.resizing = true
        root.resizeCorner = corner
        root.resizeStartScale = root.effectiveScale
        root.resizeStartX = mx
        root.resizeStartY = my
    }
    function moveResize(mx, my) {
        if (!root.resizing) return
        var dx = mx - root.resizeStartX
        var dy = my - root.resizeStartY
        var horizontal = root.resizeCorner.indexOf("r") !== -1 ? dx : -dx
        var vertical = root.resizeCorner.indexOf("b") !== -1 ? dy : -dy
        var change = (horizontal / root.baseSurfaceWidth + vertical / root.baseSurfaceHeight) / 2
        var next = Math.max(0.7, Math.min(1.8, root.maxFitScale, root.resizeStartScale + change))
        WidgetConfig.previewScale("stats", next)
    }
    function endResize() {
        if (!root.resizing) return
        root.resizing = false
        WidgetConfig.setStatsScale(WidgetConfig.statsScale)
    }

    anchors { top: true; bottom: true; left: true; right: true }
    implicitWidth: 0
    implicitHeight: 0
    visible: WidgetConfig.statsEnabled
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-desktop-stats"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region { item: root.minimal && !WidgetConfig.editMode && minimalLoader.item ? minimalLoader.item.maskArea : surface }

    // The unfurnished face has no background or compositor blur outside edit mode.
    readonly property bool showGlass: !(root.minimal && !WidgetConfig.editMode)

    BackgroundEffect.blurRegion: Region {
        radius: surface.radius
        item: Theme.glassEnabled && Theme.glassBlur && root.showGlass ? surface : null
    }

    Rectangle {
        id: surface
        width: root.surfaceWidth
        height: root.surfaceHeight
        x: root.resolveX()
        y: root.resolveY()
        radius: (Theme.materialActive ? 22 : Theme.glassEnabled ? 20 : 12) * root.effectiveScale
        color: !root.showGlass ? "transparent" : Theme.glassEnabled
            ? Theme.glassTint(Theme.bg, 0.78 + 0.12 * Theme.glassDensity)
            : Theme.materialActive ? Theme.solidSurface : Theme.bg
        border.width: WidgetConfig.editMode ? 2 : !root.showGlass || Theme.materialActive ? 0 : 1
        border.color: WidgetConfig.editMode ? Theme.accent : Theme.glassEnabled
            ? Theme.glassTint(Theme.fg, 0.16) : Theme.surface1

        component MetricCell: Loader {
            id: cell
            required property bool memory
            width: root.cardWidth; height: root.cardHeight
            active: !root.minimal
            sourceComponent: root.graphMode ? graph : dial
            readonly property string name: memory ? root.ramName : root.cpuName
            readonly property string description: memory ? root.ramDetail : root.cpuDetail
            readonly property real reading: memory ? root.ramReading : root.cpuReading
            readonly property color ink: memory ? Theme.accent2 : Theme.accent
            Component {
                id: dial
                MetricRingWidget {
                    label: cell.name; detail: cell.description; value: cell.reading; accent: cell.ink
                    animationsEnabled: WidgetConfig.statsEnabled
                }
            }
            Component {
                id: graph
                MetricGraphWidget {
                    label: cell.name; detail: cell.description; value: cell.reading; accent: cell.ink
                    history: cell.memory ? SystemStats.ramHistory : root.cpuTrace
                }
            }
        }
        Item {
            visible: !root.minimal
            width: root.baseSurfaceWidth; height: root.baseSurfaceHeight
            scale: root.effectiveScale
            transformOrigin: Item.TopLeft
            MetricCell { x: root.pad; y: root.pad; memory: false }
            MetricCell {
                memory: true
                x: root.pad + (root.column ? 0 : root.cardWidth + root.gap)
                y: root.pad + (root.column ? root.cardHeight + root.gap : 0)
            }
            Rectangle {
                x: root.column ? root.pad : Math.floor(root.gridWidth / 2) + root.pad
                y: root.column ? Math.floor(root.gridHeight / 2) + root.pad : root.pad + 3
                width: root.column ? root.cardWidth : 1
                height: root.column ? 1 : root.cardHeight - 6
                color: Theme.glassTint(Theme.fg, 0.14)
            }
        }
        Loader {
            id: minimalLoader
            active: root.minimal
            anchors.fill: parent
            anchors.margins: root.pad * root.effectiveScale
            sourceComponent: MinimalStatsWidget {
                alignRight: root.minimalRight
                uiScale: root.effectiveScale
                cellWidth: root.cardWidth; cellHeight: root.cardHeight; gap: root.gap
                cpuLabel: root.cpuName; ramLabel: root.ramName
                cpuValue: root.cpuReading; ramValue: root.ramReading
                cpuDetail: root.cpuDetail; ramDetail: root.ramDetail
            }
        }

        MouseArea {
            id: moveArea
            anchors.fill: parent
            enabled: WidgetConfig.editMode
            z: 10
            cursorShape: Qt.SizeAllCursor
            onPressed: mouse => {
                const scene = moveArea.mapToItem(null, mouse.x, mouse.y)
                root.beginDrag(scene.x, scene.y)
            }
            onPositionChanged: mouse => {
                const scene = moveArea.mapToItem(null, mouse.x, mouse.y)
                root.moveDrag(scene.x, scene.y)
            }
            onReleased: root.endDrag()
            onCanceled: root.endDrag()
        }

        Repeater {
            model: ["tl", "tr", "bl", "br"]
            Rectangle {
                id: resizeHandle
                required property var modelData
                width: 14
                height: 14
                radius: 4
                x: resizeHandle.modelData.indexOf("l") !== -1 ? 2 : parent.width - 16
                y: resizeHandle.modelData.indexOf("t") !== -1 ? 2 : parent.height - 16
                visible: WidgetConfig.editMode
                color: handleMouse.containsMouse ? Theme.accent2 : Theme.accent
                border.color: Theme.bg
                border.width: 1
                z: 20

                MouseArea {
                    id: handleMouse
                    anchors.fill: parent
                    cursorShape: resizeHandle.modelData === "tl" || resizeHandle.modelData === "br"
                                ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                    onPressed: mouse => {
                        const scene = handleMouse.mapToItem(null, mouse.x, mouse.y)
                        root.beginResize(resizeHandle.modelData, scene.x, scene.y)
                    }
                    onPositionChanged: mouse => {
                        const scene = handleMouse.mapToItem(null, mouse.x, mouse.y)
                        root.moveResize(scene.x, scene.y)
                    }
                    onReleased: root.endResize()
                    onCanceled: root.endResize()
                }
            }
        }
    }
}
