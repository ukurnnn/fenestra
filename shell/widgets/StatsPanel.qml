pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "WidgetGeometry.js" as Geometry

PanelWindow {
    id: root

    function normalizeDockEdge(v) {
        return ["top", "left", "right", "bottom"].indexOf(v) !== -1 ? v : "bottom"
    }
    readonly property string dockEdge: DockConfig.enabled && DockConfig.resolvedPins.length > 0
                                       ? normalizeDockEdge(DockConfig.position) : ""
    readonly property int dockThickness: root.dockEdge !== "" ? Math.round(DockConfig.iconSize * 1.9) + 8 : 0
    readonly property var reserves: Geometry.insets(width, height, BarConfig.position ?? "top",
        BarConfig.panelThickness ?? (BarConfig.style === "full" ? 44 : 52), dockEdge, dockThickness)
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
    readonly property int metricCount: 2
    readonly property int cardWidth: root.minimal ? (root.column ? 180 : 360) : (root.graphMode ? 160 : 116)
    readonly property int cardHeight: root.minimal ? (root.column ? 200 : 110) : 116
    readonly property int gap: 12
    readonly property int pad: 12
    readonly property int gridWidth: root.minimal ? root.cardWidth : (root.column ? root.cardWidth : root.cardWidth * root.metricCount + root.gap * (root.metricCount - 1))
    readonly property int gridHeight: root.minimal ? root.cardHeight : (root.column ? root.cardHeight * root.metricCount + root.gap * (root.metricCount - 1) : root.cardHeight)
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

    // Фон панели — общий GlassSurface по текущему стилю темы + композитный blur.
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
        radius: 18
        color: "transparent"

        GlassSurface {
            anchors.fill: parent
            visible: root.showGlass
            radius: surface.radius
            base: Theme.glassPanel
            edge: WidgetConfig.editMode ? Theme.accent : Theme.glassEdge
            borderWidth: WidgetConfig.editMode ? 2 : 1
        }

        Component {
            id: cpuRing
            MetricRingWidget {
                width: root.cardWidth
                height: root.cardHeight
                glyph: "󰍛"
                detail: "CPU"
                value: SystemStats.cpuUsage
                animationsEnabled: WidgetConfig.statsEnabled
            }
        }

        Component {
            id: cpuGraph
            MetricGraphWidget {
                width: root.cardWidth
                height: root.cardHeight
                glyph: "󰍛"
                detail: "CPU"
                value: SystemStats.cpuUsage
                history: SystemStats.cpuHistory
            }
        }

        Component {
            id: ramRing
            MetricRingWidget {
                width: root.cardWidth
                height: root.cardHeight
                glyph: "󰘚"
                detail: SystemStats.ramUsedMb + "/" + SystemStats.ramTotalMb + " MB"
                value: SystemStats.ramUsage
                animationsEnabled: WidgetConfig.statsEnabled
            }
        }

        Component {
            id: ramGraph
            MetricGraphWidget {
                width: root.cardWidth
                height: root.cardHeight
                glyph: "󰘚"
                detail: SystemStats.ramUsedMb + "/" + SystemStats.ramTotalMb + " MB"
                value: SystemStats.ramUsage
                history: SystemStats.ramHistory
            }
        }

        Item {
            visible: !root.minimal
            width: root.baseSurfaceWidth
            height: root.baseSurfaceHeight
            scale: root.effectiveScale
            transformOrigin: Item.TopLeft

            Flow {
                anchors.centerIn: parent
                width: root.gridWidth
                height: root.gridHeight
                spacing: root.gap
                flow: root.column ? Flow.TopToBottom : Flow.LeftToRight

                Loader {
                    width: root.cardWidth
                    height: root.cardHeight
                    sourceComponent: root.graphMode ? cpuGraph : cpuRing
                }

                Loader {
                    width: root.cardWidth
                    height: root.cardHeight
                    sourceComponent: root.graphMode ? ramGraph : ramRing
                }
            }
        }

        // Минимальная статистика — без масштабируемой обёртки (Region маски
        // не угнаться за трансформом): масштаб запечён в размеры шрифта.
        Loader {
            id: minimalLoader
            active: root.minimal
            visible: root.minimal
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            sourceComponent: root.minimal ? minimalStats : null
        }

        Component {
            id: minimalStats
            MinimalStatsWidget {
                alignRight: root.minimalRight
                uiScale: root.effectiveScale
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
