pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "." as Parts
import "WidgetGeometry.js" as Geometry

PanelWindow {
    id: root

    property var output: MonitorLayouts.primary
    screen: output
    readonly property var settings: placement.settings
    readonly property bool editing: WidgetConfig.editOn(output)
    readonly property var anchorReserves: Geometry.screenInsets(width, height, MonitorLayouts, output)
    readonly property var reserves: placement.freePlacement ? ({left:0, top:0, right:0, bottom:0}) : anchorReserves
    readonly property int topReserve: reserves.top
    readonly property int bottomReserve: reserves.bottom
    readonly property int leftReserve: reserves.left
    readonly property int rightReserve: reserves.right
    readonly property rect anchorSafeRect: Qt.rect(anchorReserves.left, anchorReserves.top,
        Math.max(0, width - anchorReserves.left - anchorReserves.right),
        Math.max(0, height - anchorReserves.top - anchorReserves.bottom))
    readonly property rect safeRect: Qt.rect(0, 0, width, height)
    // Layout Studio edits the same placement transaction as desktop handles.
    readonly property var mapPlacement: placement
    readonly property bool manipulating: placement.dragging || placement.resizing
    property bool peerManipulating: false
    property bool editorCovered: false
    onEditorCoveredChanged: if (editorCovered) { placement.cancelDrag(); placement.cancelResize() }
    readonly property rect widgetRect: Qt.rect(surface.x, surface.y, surface.width, surface.height)
    property rect peerWidgetRect: Qt.rect(0, 0, 0, 0)
    property bool gridOwner: true
    readonly property bool gridActive: gridOwner && shown && root.editing && placement.grid.visible
    readonly property bool gridInstantiated: !!editGrid.item

    readonly property bool graphMode: settings.mode === "graph"
    readonly property bool minimal: settings.mode === "minimal"
    readonly property bool minimalRight: {
        var p = settings.position
        if (p === "custom") return settings.x > 0.5
        return p === "top-right" || p === "bottom-right"
    }
    readonly property bool column: settings.orientation === "column"
    readonly property string cpuName: I18n.t("Процессор", "Processor")
    readonly property string ramName: I18n.t("Память", "Memory")
    // The first /proc/stat reading establishes a baseline, not a usage sample.
    // Never draw the sampler's initial zero as a measured idle/spike transition.
    readonly property var cpuTrace: {
        if (!shown && !visible) return []
        const history = SystemStats.cpuHistory
        return history.length < SystemStats.historyLimit || SystemStats.sampleCount <= SystemStats.historyLimit
            ? history.slice(1) : history
    }
    readonly property real cpuReading: cpuTrace.length ? SystemStats.cpuUsage : -1
    readonly property real ramReading: (shown || visible) && SystemStats.ramTotalMb > 0 ? SystemStats.ramUsage : -1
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
    readonly property string ramDetail: shown || visible ? capacityText(SystemStats.ramUsedMb, SystemStats.ramTotalMb) : ""

    FontMetrics { id: smallType; font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale) }
    FontMetrics { id: labelType; font.family: FontConfig.family; font.pixelSize: Math.round(14 * FontConfig.scale); font.weight: Font.Medium }
    FontMetrics { id: numberType; font.family: FontConfig.family; font.pixelSize: Math.round(36 * FontConfig.scale); font.weight: Font.DemiBold }
    // Fit the selected typeface and its largest capacity string, not today's
    // usage. A changing number must not shift a right-anchored desktop widget.
    FontMetrics { id: unitType; font.family: FontConfig.family; font.pixelSize: Math.round(17 * FontConfig.scale); font.weight: Font.Medium }
    readonly property int cardWidth: {
        const nominal = (minimal ? 132 : graphMode ? 158 : 148) * FontConfig.scale
        // The metric method calls themselves do not subscribe to font changes.
        if (!smallType.font.family || !labelType.font.family || !numberType.font.family || !unitType.font.family)
            return Math.ceil(nominal)
        // Reserve the full headline and side dial. The limit includes the
        // maximum "100%" measurement and keeps the number out of the arc.
        return Math.ceil(Math.max(nominal,
            !minimal && !graphMode ? numberType.advanceWidth("100") + unitType.advanceWidth("%") + 54 * FontConfig.scale : 0,
            smallType.advanceWidth(capacityText(SystemStats.ramTotalMb, SystemStats.ramTotalMb)) + 2,
            labelType.advanceWidth(cpuName), labelType.advanceWidth(ramName)))
    }
    readonly property int cardHeight: Math.ceil(numberType.height + labelType.height + smallType.height
        + (graphMode ? 48 : 7) * FontConfig.scale)
    readonly property int gap: Math.round((column ? 20 : 28) * FontConfig.scale)
    readonly property int pad: Math.ceil(16 * FontConfig.scale)
    readonly property int gridWidth: column ? cardWidth : 2 * cardWidth + gap
    readonly property int gridHeight: column ? 2 * cardHeight + gap : cardHeight
    readonly property int baseSurfaceWidth: root.gridWidth + root.pad * 2
    readonly property int baseSurfaceHeight: root.gridHeight + root.pad * 2
    readonly property real maxFitScale: Geometry.fit(width, height, baseSurfaceWidth, baseSurfaceHeight, reserves)
    readonly property real effectiveScale: placement.effectiveScale
    readonly property int surfaceWidth: root.baseSurfaceWidth * root.effectiveScale
    readonly property int surfaceHeight: root.baseSurfaceHeight * root.effectiveScale

    WidgetPlacement {
        id: placement
        kind: "stats"
        safeRect: root.safeRect
        anchorRect: root.anchorSafeRect
        outputScreen: root.output
        outputScale: root.devicePixelRatio
        outputWidth: root.width; outputHeight: root.height
        baseWidth: root.baseSurfaceWidth; baseHeight: root.baseSurfaceHeight
        surfaceWidth: root.surfaceWidth; surfaceHeight: root.surfaceHeight
        fitScale: root.maxFitScale
    }
    // Keep the panel's placement API for the mouse handlers and shell tests.
    function resolveX() { return placement.x }
    function resolveY() { return placement.y }
    function beginDrag(mx, my) { placement.beginDrag(mx, my, true) }
    function moveDrag(mx, my) { placement.moveDrag(mx, my) }
    function endDrag() { placement.endDrag() }
    function beginResize(corner, mx, my) { placement.beginResize(corner, mx, my, true) }
    function moveResize(mx, my) { placement.moveResize(mx, my) }
    function endResize() { placement.endResize() }

    anchors { top: true; bottom: true; left: true; right: true }
    implicitWidth: 0
    implicitHeight: 0
    readonly property bool shown: !!output && settings.enabled
    onShownChanged: if (!shown) { placement.cancelDrag(); placement.cancelResize() }
    Parts.WidgetPresence { id: presence; host: root; shown: root.shown }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    // A manually placed plate can be entirely inside the bar/dock footprint.
    // Expose its own hitbox during edit, including repeat grabs from the edge;
    // ordinary desktop widgets and ones behind an open shell dialog stay low.
    WlrLayershell.layer: root.editing && !root.editorCovered && !root.peerManipulating
                         ? WlrLayer.Overlay : WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-desktop-stats"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {
        // Moving the input region out from under a pressed pointer cancels
        // the implicit grab on Hyprland. The stable region exists only while
        // this window owns an actual gesture; release/cancel restores pass-through.
        // A passive plate has no input handlers. Leave the entire desktop
        // clickable until the user actually enters edit mode on this output.
        item: !root.shown || !root.editing ? null : placement.capturing ? root.contentItem : surface
    }

    // The unfurnished face has no background or compositor blur outside edit mode.
    readonly property bool showGlass: !(root.minimal && !root.editing)

    BackgroundEffect.blurRegion: Region {
        radius: surface.radius
        item: Theme.glassEnabled && Theme.glassBlur && root.showGlass && root.shown ? surface : null
    }

    // Keep guides on the desktop even when Hyprland lifts a captured plate.
    LazyLoader {
        id: editGrid
        active: root.gridActive
        WidgetEditGrid {
            screen: root.output
            safeRect: root.safeRect
            ownRect: root.widgetRect
            peerRect: root.peerWidgetRect
            step: placement.grid.size
        }
    }

    Parts.WidgetPlate {
        id: surface
        editing: root.editing
        opacity: presence.progress
        scale: root.minimal ? 1 : presence.spatialScale
        width: root.surfaceWidth
        height: root.surfaceHeight
        x: root.resolveX()
        y: root.resolveY()
        furnished: root.showGlass
        uiScale: root.effectiveScale

        component MetricCell: Parts.WidgetFaceLoader {
            id: cell
            required property bool memory
            width: root.cardWidth; height: root.cardHeight
            active: !root.minimal && (root.shown || root.visible)
            transitionEnabled: Theme.materialMotion && !root.editing && root.shown && presence.progress === 1
            sourceComponent: root.graphMode ? graph : dial
            readonly property string name: memory ? root.ramName : root.cpuName
            readonly property string description: memory ? root.ramDetail : root.cpuDetail
            readonly property real reading: memory ? root.ramReading : root.cpuReading
            readonly property color ink: surface.readableAccent(memory ? Theme.accent2 : Theme.accent)
            Component {
                id: dial
                MetricRingWidget {
                    label: cell.name; detail: cell.description; value: cell.reading; accent: cell.ink
                    readingFill: surface.inkReference
                    animationsEnabled: root.shown
                }
            }
            Component {
                id: graph
                MetricGraphWidget {
                    label: cell.name; detail: cell.description; value: cell.reading; accent: cell.ink
                    readingFill: surface.inkReference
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
                color: Theme.glassTint(Theme.readableInk(Theme.fg, surface.inkReference), 0.14)
            }
        }
        Parts.WidgetFaceLoader {
            id: minimalLoader
            transitionEnabled: Theme.materialMotion && !root.editing && root.shown && presence.progress === 1
            active: root.minimal && (root.shown || root.visible)
            anchors.fill: parent
            anchors.margins: root.pad * root.effectiveScale
            sourceComponent: MinimalStatsWidget {
                vertical: root.column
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
            preventStealing: true
            anchors.fill: parent
            enabled: root.editing && root.shown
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
            onCanceled: placement.cancelDrag()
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
                visible: root.editing && root.shown
                color: handleMouse.containsMouse ? Theme.accent2 : Theme.accent
                border.color: Theme.bg
                border.width: 1
                z: 20

                MouseArea {
                    id: handleMouse
                    preventStealing: true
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
                    onCanceled: placement.cancelResize()
                }
            }
        }
    }
}
