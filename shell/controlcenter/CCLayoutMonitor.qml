pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import ".."

// A plan, not a wallpaper thumbnail. Every widget rectangle comes directly
// from the live layer surface, including corner anchors and temporary drags.
Rectangle {
    id: plan
    required property var output
    required property var controller
    property var desktopMap: null
    readonly property bool current: !desktopMap || desktopMap.output === output
    readonly property var transfer: desktopMap?.preview?.target === output ? desktopMap.preview : null
    readonly property string highlightedEdge: transfer?.box ? "" : transfer?.changes.position ?? dropEdge
    property bool watchingBar: false
    required property string selection
    signal picked(string part)
    signal dropped(string part, string edge)
    property var edgeDrag: null
    property string dropEdge: ""
    function moveEdge(part, from, x, y) {
        if (!edgeDrag) return
        const p = from.mapToItem(screenFrame, x, y)
        if (!dropEdge && !desktopMap?.preview && Math.hypot(p.x - edgeDrag.x, p.y - edgeDrag.y) < 3) return
        if (desktopMap) {
            desktopMap.track(part, from.mapToItem(desktopMap, x, y), null)
            return
        }
        const distances = [p.x, p.y, screenFrame.width - p.x, screenFrame.height - p.y]
        dropEdge = ["left", "top", "right", "bottom"][distances.indexOf(Math.min(...distances))]
    }
    readonly property int ow: Math.max(1, output?.width ?? 1)
    readonly property int oh: Math.max(1, output?.height ?? 1)
    readonly property string barEdge: BarConfig.edgeOn(output)
    readonly property string dockEdge: DockConfig.edgeOn(output)
    function boundsFor(part) {
        return desktopMap ? controller?.boundsOn(output, part)
            : part === "clock" ? controller?.clockWidgetRect
            : part === "stats" ? controller?.statsWidgetRect : controller?.panelBounds?.(part)
    }
    readonly property var clockRect: boundsFor("clock") ?? Qt.rect(0, 0, 0, 0)
    readonly property var statsRect: boundsFor("stats") ?? Qt.rect(0, 0, 0, 0)
    function same(a, b) { return !!a && !!b && a.name === b.name }
    readonly property bool clockHere: desktopMap ? MonitorLayouts.settings(output, "clock").enabled
        : same(output, controller?.clockWidgetScreen) && WidgetConfig.clocksEnabled
    readonly property bool statsHere: desktopMap ? MonitorLayouts.settings(output, "stats").enabled
        : same(output, controller?.statsWidgetScreen) && WidgetConfig.statsEnabled
    // Manual placement uses all logical output pixels, even behind the
    // bar or dock. Corner presets can still reserve space in the real panels;
    // their resulting rectangles are projected directly by the markers.
    readonly property rect gridBounds: Qt.rect(0, 0, ow, oh)

    implicitHeight: Math.round(160 * FontConfig.scale)
    color: Theme.glassPanelStrong
    border.color: Theme.glassBorderStrong
    radius: desktopMap ? 0 : Theme.tileRadius
    clip: true
    readonly property var grid: WidgetConfig.gridOn(output)
    readonly property bool gridPreview: visible && (desktopMap || clockHere || statsHere) && grid.visible
    readonly property color ink: controller?.labelInk ?? Theme.fg
    readonly property color secondaryInk: controller?.detailInk ?? Theme.fg
    readonly property bool wide: !desktopMap && width >= 426 * FontConfig.scale && height >= 120 * FontConfig.scale
    readonly property real pad: Math.min(12 * FontConfig.scale, width / 10)
    readonly property real viewportWidth: Math.max(1, (wide ? width * 0.67 : width) - 2 * pad)
    readonly property real ratio: desktopMap?.ratio ?? Math.max(0, Math.min(viewportWidth / ow, (height - 2 * pad) / oh))

    readonly property string helpText: !clockHere && !statsHere
        ? I18n.t("На этом экране нет виджетов. Выбери другой монитор или включи виджет ниже.",
                 "No widgets on this output. Choose another monitor or enable a widget below.")
        : I18n.t("Тяни виджет, чтобы переместить. Потяни за угол, чтобы изменить размер. Esc отменяет.",
                                              "Drag a widget to move it. Drag its corner to resize. Esc cancels.")
    property var gesture: null
    property bool pastThreshold: false
    function owner(part) {
        if (desktopMap) return controller?.placementOn(output, part)
        return part === "clock" ? controller?.clockMapPlacement : controller?.statsMapPlacement
    }
    function start(part, corner, from, mx, my) {
        cancelGesture()
        picked(part)
        const widget = owner(part)
        if (!widget || widget.outputScreen !== output || !ratio || widget.dragging || widget.resizing
            || !(part === "clock" ? clockHere : statsHere)) return false
        const pt = from.mapToItem(screenFrame, mx, my)
        pastThreshold = false
        if (desktopMap) desktopMap.begin(plan)
        gesture = {part, widget, corner, press:pt,
                   grabX:(pt.x / ratio - widget.x) / Math.max(1, widget.surfaceWidth),
                   grabY:(pt.y / ratio - widget.y) / Math.max(1, widget.surfaceHeight)}
        if (corner) widget.beginResize(corner, pt.x / ratio, pt.y / ratio)
        else widget.beginDrag(pt.x / ratio, pt.y / ratio)
        return true
    }
    function move(from, mx, my) {
        const g = gesture
        if (!g) return
        // The shared placement invalidates gestures on hotplug, logical-size
        // or fractional-DPR changes. Never resume one from stale coordinates.
        if (!g.widget || !(g.corner ? g.widget.resizing : g.widget.dragging)
            || g.widget.outputScreen !== output || !ratio) { cancelGesture(); return }
        const pt = from.mapToItem(screenFrame, mx, my)
        if (!pastThreshold && Math.max(Math.abs(pt.x-g.press.x), Math.abs(pt.y-g.press.y)) < 3) return
        pastThreshold = true
        if (g.corner) g.widget.moveResize(pt.x / ratio, pt.y / ratio)
        else if (!desktopMap || !desktopMap.track(g.part, from.mapToItem(desktopMap, mx, my), g))
            g.widget.moveDrag(pt.x / ratio, pt.y / ratio)
    }
    function end(from, mx, my) {
        move(from, mx, my)
        const g = gesture
        if (!g) return
        if (!pastThreshold) { cancelGesture(); return }
        if (desktopMap?.preview) { desktopMap.finish(); return }
        if (desktopMap) desktopMap.clear(plan)
        gesture = null
        if (g.corner) g.widget.endResize()
        else g.widget.endDrag()
    }
    function cancelGesture() {
        if (desktopMap) desktopMap.clear(plan)
        edgeDrag = null
        dropEdge = ""
        const g = gesture
        gesture = null
        if (!g?.widget) return
        if (g.corner) g.widget.cancelResize()
        else g.widget.cancelDrag()
    }
    onOutputChanged: cancelGesture()
    onRatioChanged: cancelGesture()
    onClockHereChanged: if (!clockHere && gesture?.part === "clock") cancelGesture()
    onStatsHereChanged: if (!statsHere && gesture?.part === "stats") cancelGesture()
    onSelectionChanged: if (gesture && gesture.part !== selection) cancelGesture()
    onVisibleChanged: if (!visible) cancelGesture()
    Component.onDestruction: cancelGesture()
    Connections {
        target: plan.gesture?.widget ?? null
        function onDraggingChanged() {
            if (plan.gesture && !plan.gesture.corner && !plan.gesture.widget.dragging) plan.cancelGesture()
        }
        function onResizingChanged() {
            if (plan.gesture?.corner && !plan.gesture.widget.resizing) plan.cancelGesture()
        }
    }
    Connections {
        target: plan.controller
        function onVisibleChanged() { if (!plan.controller?.visible) plan.cancelGesture() }
    }
    Shortcut {
        sequence: "Escape"
        enabled: plan.gesture !== null || plan.edgeDrag !== null
        context: Qt.WindowShortcut
        onActivated: plan.cancelGesture()
    }
    Rectangle {
        id: screenFrame
        x: plan.wide ? (plan.width * 0.67 - width) / 2 : (plan.width - width) / 2
        y: (plan.height - height) / 2
        width: plan.ow * plan.ratio
        height: plan.oh * plan.ratio
        color: Theme.chipFill
        border.color: plan.desktopMap && (plan.current || plan.transfer) ? Theme.accent : plan.secondaryInk
        border.width: plan.desktopMap && plan.current ? 2 : 1
        radius: 3
        clip: true

        MouseArea {
            anchors.fill: parent
            enabled: !!plan.desktopMap
            onClicked: plan.picked("")
        }
        Text {
            visible: !!plan.desktopMap && parent.height > 32
            anchors.centerIn: parent
            width: parent.width * 0.88
            text: plan.output?.name ?? ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            font.family: FontConfig.family
            font.bold: plan.current
            font.pixelSize: Math.min(14 * FontConfig.scale, Math.max(10, parent.height * 0.1))
            color: plan.current ? plan.ink : plan.secondaryInk
        }

        Item {
            id: lattice
            visible: plan.gridPreview
            x: plan.gridBounds.x * plan.ratio
            y: plan.gridBounds.y * plan.ratio
            width: plan.gridBounds.width * plan.ratio
            height: plan.gridBounds.height * plan.ratio
            clip: true
            // At thumbnail sizes show every nth line, keeping the real origin.
            readonly property real step: Math.max(1, plan.grid.size * plan.ratio)
            readonly property real interval: step * Math.max(1, Math.ceil(5 / step))
            Repeater {
                model: lattice.visible ? Math.min(150, Math.ceil(lattice.width / lattice.interval) + 1) : 0
                Rectangle {
                    required property int index
                    x: Math.round(index * lattice.interval)
                    width: 1; height: lattice.height
                    color: plan.secondaryInk; opacity: 0.13
                }
            }
            Repeater {
                model: lattice.visible ? Math.min(100, Math.ceil(lattice.height / lattice.interval) + 1) : 0
                Rectangle {
                    required property int index
                    y: Math.round(index * lattice.interval)
                    width: lattice.width; height: 1
                    color: plan.secondaryInk; opacity: 0.13
                }
            }
        }

        component Mark: Rectangle {
            id: mark
            required property string part
            required property string title
            readonly property bool selected: plan.selection === part
            readonly property color ink: Theme.tileInk(selected, hit.containsMouse, false, color)
            property bool hotspot: true
            radius: Math.min(4, width / 3, height / 3)
            color: Theme.tileFill(selected, hit.containsMouse)
            border.width: selected ? 2 : 1
            border.color: selected ? Theme.accent : plan.secondaryInk
            Accessible.role: Accessible.Button
            Accessible.name: title
            Accessible.onPressAction: plan.picked(part)
            MouseArea {
                id: hit
                anchors.fill: parent
                anchors.margins: -2
                enabled: mark.hotspot
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: plan.picked(mark.part)
            }
        }

        component EdgeMark: Mark {
            id: edgeMark
            hotspot: false
            MouseArea {
                anchors.fill: parent
                anchors.margins: -2
                preventStealing: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onPressed: e => {
                    plan.cancelGesture()
                    if (plan.desktopMap) plan.desktopMap.begin(plan)
                    plan.edgeDrag = mapToItem(screenFrame, e.x, e.y)
                }
                onPositionChanged: e => plan.moveEdge(edgeMark.part, this, e.x, e.y)
                onReleased: e => {
                    if (!plan.edgeDrag) return
                    plan.moveEdge(edgeMark.part, this, e.x, e.y)
                    if (plan.desktopMap?.preview) { plan.desktopMap.finish(); return }
                    const target = plan.dropEdge
                    plan.cancelGesture()
                    if (target) plan.dropped(edgeMark.part, target)
                    else plan.picked(edgeMark.part)
                }
                onCanceled: plan.cancelGesture()
            }
            required property string edge
            property string boundsPart: part
            readonly property var bounds: edge ? plan.boundsFor(boundsPart) : null
            readonly property bool vertical: edge === "left" || edge === "right"
            width: (bounds?.width ?? 0) * plan.ratio
            height: (bounds?.height ?? 0) * plan.ratio
            x: (bounds?.x ?? 0) * plan.ratio
            y: (bounds?.y ?? 0) * plan.ratio
            visible: edge !== "" && width > 0 && height > 0
        }
        EdgeMark {
            id: bar
            part: "bar"; title: I18n.t("Панель", "Bar")
            edge: plan.barEdge
            readonly property bool islands: (plan.desktopMap ? MonitorLayouts.settings(plan.output, "bar").style : BarConfig.style) === "islands"
            color: islands ? "transparent" : Theme.tileFill(selected, false)
            border.width: islands ? 0 : (selected ? 2 : 1)
            clip: true
            // Watch only the visible map. The same clipping and scroll offset
            // as on the panel apply to all modules, including transient ones.
            readonly property var live: !visible || !plan.watchingBar ? null
                : plan.desktopMap ? plan.controller?.studioBarOn(plan.output) : plan.controller.studioBar()
            Item {
                id: viewport
                readonly property Item source: bar.live?.viewport ?? null
                x: !source || !bar.live ? 0 : (source.x + (bar.edge === "right" ? plan.ow - bar.live.panel.width : 0)) * plan.ratio - bar.x
                y: !source || !bar.live ? 0 : (source.y + (bar.edge === "bottom" ? plan.oh - bar.live.panel.height : 0)) * plan.ratio - bar.y
                width: (source?.width ?? 0) * plan.ratio
                height: (source?.height ?? 0) * plan.ratio
                clip: true
                Repeater {
                    model: bar.live?.items ?? []
                    Rectangle {
                        id: moduleMark
                        required property Item modelData
                        TransformWatcher {
                            id: mapped
                            a: viewport.source
                            b: moduleMark.modelData
                        }
                        function project(_transform) {
                            if (!modelData || !viewport.source) return Qt.rect(0,0,0,0)
                            return modelData.mapToItem(viewport.source, 0, 0, modelData.width, modelData.height)
                        }
                        readonly property rect area: project(mapped.transform)
                        x: area.x * plan.ratio
                        y: area.y * plan.ratio
                        width: area.width * plan.ratio
                        height: area.height * plan.ratio
                        radius: Math.min(4, width / 2, height / 2)
                        color: bar.islands ? Theme.tileFill(bar.selected, false) : "transparent"
                        border.width: bar.islands ? 1 : 0
                        border.color: bar.selected ? Theme.accent : plan.secondaryInk
                        Rectangle {
                            anchors.centerIn: parent
                            width: bar.vertical ? 2 : parent.width * 0.67
                            height: bar.vertical ? parent.height * 0.67 : 2
                            radius: 1
                            color: bar.selected ? Theme.accent : plan.secondaryInk
                            opacity: 0.7
                        }
                    }
                }
            }
        }
        EdgeMark {
            id: dock
            part: "dock"; title: I18n.t("Док", "Dock")
            edge: plan.dockEdge
            Grid {
                id: pinMarks
                anchors.centerIn: parent
                readonly property real iconSize: plan.desktopMap ? MonitorLayouts.settings(plan.output, "dock").iconSize : DockConfig.effectiveIconSize
                readonly property real cell: iconSize * plan.ratio
                readonly property real pitch: cell + Math.round(iconSize * .11) * plan.ratio
                columns: dock.vertical ? 1 : Math.max(1, marks.count)
                spacing: pitch - cell * .76
                Repeater {
                    id: marks
                    model: !dock.visible || !pinMarks.pitch ? 0 : Math.min(Math.max(1, DockConfig.resolvedPinsOn(plan.output).length),
                        Math.floor((dock.vertical ? dock.height : dock.width) / pinMarks.pitch))
                    Rectangle { width: pinMarks.cell * .76; height: width; radius: width / 4; color: dock.ink }
                }
            }
        }
        EdgeMark {
            part: "island"; title: "Dynamic Island"
            readonly property var config: plan.desktopMap ? MonitorLayouts.settings(plan.output, part) : null
            edge: config?.enabled ? config.position : ""
            radius: Math.min(width, height) / 2
            color: Theme.accent
        }
        EdgeMark {
            part: "extensions"; title: I18n.t("Расширения", "Extensions")
            edge: plan.desktopMap ? "left" : ""
        }
        EdgeMark {
            part: "extensions"; title: I18n.t("Расширения", "Extensions")
            boundsPart: "extensionsRight"
            edge: plan.desktopMap ? "right" : ""
        }
        Rectangle {
            visible: !!plan.highlightedEdge
            readonly property bool vertical: ["left", "right"].includes(plan.highlightedEdge)
            width: vertical ? 4 : parent.width
            height: vertical ? parent.height : 4
            x: plan.highlightedEdge === "right" ? parent.width - width : 0
            y: plan.highlightedEdge === "bottom" ? parent.height - height : 0
            color: Theme.accent
            z: 5
        }
        Rectangle {
            readonly property var box: plan.transfer?.box
            visible: !!box
            x: (box?.x ?? 0) * plan.ratio
            y: (box?.y ?? 0) * plan.ratio
            width: (box?.width ?? 0) * plan.ratio
            height: (box?.height ?? 0) * plan.ratio
            color: Theme.tileFill(true, false)
            border.color: Theme.accent
            z: 5
        }
        Repeater {
            model: plan.transfer?.box || (plan.gesture && plan.pastThreshold && !plan.desktopMap?.preview) ? 4 : 0
            Rectangle {
                required property int index
                readonly property var box: plan.transfer?.box ?? (plan.selection === "clock" ? plan.clockRect : plan.statsRect)
                z: 6
                width: index < 2 ? 1 : screenFrame.width
                height: index < 2 ? screenFrame.height : 1
                x: index < 2 ? (box.x + index * box.width) * plan.ratio : 0
                y: index < 2 ? 0 : (box.y + (index - 2) * box.height) * plan.ratio
                color: Theme.accent
                opacity: 0.8
            }
        }
        component WidgetMark: Mark {
            id: marker
            required property var bounds
            readonly property var placement: plan.owner(part)
            readonly property string gripCorner: {
                if (plan.gesture?.part === part && plan.gesture.corner) return plan.gesture.corner
                const a = placement?.anchor ?? ""
                if (a !== "custom")
                    return (a.startsWith("top") ? "b" : "t") + (a.endsWith("right") ? "l" : "r")
                // Point into the screen, even for custom widgets flush with an edge.
                return (bounds.y + bounds.height/2 < plan.oh/2 ? "b" : "t")
                     + (bounds.x + bounds.width/2 < plan.ow/2 ? "r" : "l")
            }
            hotspot: false
            z: selected ? 3 : 2
            x: bounds.x * plan.ratio
            y: bounds.y * plan.ratio
            width: bounds.width * plan.ratio
            height: bounds.height * plan.ratio
            MouseArea {
                id: mover
                anchors.fill: parent
                preventStealing: true
                hoverEnabled: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onPressed: e => { e.accepted = plan.start(marker.part, "", mover, e.x, e.y) }
                onPositionChanged: e => { if (pressed) plan.move(mover, e.x, e.y) }
                onReleased: e => plan.end(mover, e.x, e.y)
                onCanceled: plan.cancelGesture()
            }
            Item {
                id: handle
                objectName: "layoutMapResizeHandle"
                visible: marker.selected
                readonly property bool onRight: marker.gripCorner.endsWith("r")
                readonly property bool onBottom: marker.gripCorner.startsWith("b")
                // Keep the full hit target inside the marker so a flush
                // edge stays interactive, with room in the centre to move.
                width: Math.max(5, Math.min(15, marker.width * 0.46, marker.height * 0.7))
                height: Math.min(width, marker.height)
                x: onRight ? marker.width - width : 0
                y: onBottom ? marker.height - height : 0
                z: 2
                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(10, parent.width); height: width; radius: 2
                    border.color: plan.ink; border.width: 1
                    color: Theme.accent
                }
                MouseArea {
                    id: grip
                    anchors.fill: parent
                    preventStealing: true
                    hoverEnabled: true
                    cursorShape: handle.onRight === handle.onBottom ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                    onPressed: e => { e.accepted = plan.start(marker.part, marker.gripCorner, grip, e.x, e.y) }
                    onPositionChanged: e => { if (pressed) plan.move(grip, e.x, e.y) }
                    onReleased: e => plan.end(grip, e.x, e.y)
                    onCanceled: plan.cancelGesture()
                }
            }
        }
        WidgetMark {
            id: stats
            part: "stats"; title: I18n.t("Мониторинг", "System monitor")
            bounds: plan.statsRect; visible: plan.statsHere && width > 0 && height > 0
            Row {
                id: statsBars
                anchors.centerIn: parent
                visible: stats.width >= 12 && stats.height >= 8
                height: Math.max(4, Math.min(12, stats.height - 4))
                spacing: 1
                Repeater {
                    model: [0.42, 0.72, 0.55, 1]
                    Rectangle {
                        required property real modelData
                        anchors.bottom: statsBars.bottom
                        width: Math.max(1, Math.min(3, stats.width / 12))
                        height: Math.max(1, statsBars.height * modelData)
                        color: stats.ink; radius: 1
                    }
                }
            }
        }
        WidgetMark {
            id: clock
            part: "clock"; title: I18n.t("Часы", "Clock")
            bounds: plan.clockRect; visible: plan.clockHere && width > 0 && height > 0
            Rectangle {
                anchors.centerIn: parent
                visible: clock.width >= 12 && clock.height >= 9
                width: Math.max(5, Math.min(12, clock.height - 4, clock.width - 4)); height: width
                radius: width / 2; color: "transparent"; border.color: clock.ink
                Rectangle { x: parent.width / 2; y: parent.height / 4; width: 1; height: Math.max(1, parent.height / 4); color: clock.ink }
                Rectangle { x: parent.width / 2; y: parent.height / 2; width: Math.max(1, parent.width / 4); height: 1; color: clock.ink }
            }
        }
    }

    Column {
        visible: plan.wide
        x: plan.width * 0.67 + plan.pad / 2
        width: Math.max(0, plan.width - x - plan.pad)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5
        Text {
            width: parent.width; elide: Text.ElideRight
            text: plan.output?.name || "—"
            font.family: FontConfig.family; font.bold: true; font.pixelSize: Math.round(14 * FontConfig.scale)
            color: plan.ink
        }
        Text {
            width: parent.width; wrapMode: Text.Wrap
            text: plan.ow + " × " + plan.oh
                + (plan.gridPreview ? " · " + I18n.t("сетка ", "grid ") + plan.grid.size : "")
            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
            color: plan.secondaryInk
        }
        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            readonly property string name: plan.selection === "clock" ? I18n.t("Часы", "Clock")
                : plan.selection === "stats" ? I18n.t("Мониторинг", "System monitor")
                : plan.selection === "bar" ? I18n.t("Панель", "Bar") : I18n.t("Док", "Dock")
            readonly property var rectForSelection: plan.selection === "clock" && plan.clockHere ? plan.clockRect
                : plan.selection === "stats" && plan.statsHere ? plan.statsRect
                : plan.selection === "dock" ? dock.bounds : plan.selection === "bar" ? bar.bounds : null
            text: name + (rectForSelection && plan.height >= 160 * FontConfig.scale
                ? "\n" + Math.round(rectForSelection.width) + " × " + Math.round(rectForSelection.height)
                  + "\n← " + Math.round(rectForSelection.x) + "   → " + Math.round(plan.ow - rectForSelection.x - rectForSelection.width)
                  + "   ↑ " + Math.round(rectForSelection.y) + "   ↓ " + Math.round(plan.oh - rectForSelection.y - rectForSelection.height) : "")
            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
            color: plan.ink
        }
        Text {
            width: parent.width; wrapMode: Text.WordWrap
            text: plan.helpText
            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
            color: plan.secondaryInk
        }
    }
}
