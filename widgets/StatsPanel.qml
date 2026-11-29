pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

PanelWindow {
    id: root

    function normalizeDockEdge(v) {
        return ["top", "left", "right", "bottom"].indexOf(v) !== -1 ? v : "bottom"
    }
    readonly property string dockEdge: DockConfig.enabled && DockConfig.resolvedPins.length > 0
                                       ? normalizeDockEdge(DockConfig.position) : ""
    readonly property int dockThickness: root.dockEdge !== "" ? Math.round(DockConfig.iconSize * 1.9) + 8 : 0
    readonly property int barReserve: BarConfig.style === "full" ? 52 : 60
    readonly property int topReserve: root.barReserve + (root.dockEdge === "top" ? root.dockThickness + 8 : 0)
    readonly property int bottomReserve: root.dockEdge === "bottom" ? root.dockThickness + 12 : 12
    readonly property int leftReserve: root.dockEdge === "left" ? root.dockThickness + 12 : 12
    readonly property int rightReserve: root.dockEdge === "right" ? root.dockThickness + 12 : 12
    readonly property real snapRadius: 12

    readonly property bool graphMode: WidgetConfig.statsMode === "graph"
    readonly property bool column: WidgetConfig.statsOrientation === "column"
    readonly property int metricCount: 2 + (WidgetConfig.showNetwork ? 1 : 0) + (WidgetConfig.showTemperature ? 1 : 0)
    readonly property int cardWidth: root.graphMode ? 160 : 116
    readonly property int cardHeight: 116
    readonly property int gap: 12
    readonly property int pad: 12
    readonly property int gridWidth: root.column ? root.cardWidth : root.cardWidth * root.metricCount + root.gap * (root.metricCount - 1)
    readonly property int gridHeight: root.column ? root.cardHeight * root.metricCount + root.gap * (root.metricCount - 1) : root.cardHeight
    readonly property int surfaceWidth: root.gridWidth + root.pad * 2
    readonly property int surfaceHeight: root.gridHeight + root.pad * 2

    property bool dragging: false
    property real dragMouseX: 0
    property real dragMouseY: 0
    property real dragOriginX: 0
    property real dragOriginY: 0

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
        if (!root.dragging) return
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

    function rateText() {
        if (SystemStats.netRxBps >= 1048576) return (SystemStats.netRxBps / 1048576).toFixed(1) + " MB/s"
        return Math.round(SystemStats.netRxBps / 1024) + " KB/s"
    }
    function tempText() {
        return SystemStats.tempC < 0 ? "—" : Math.round(SystemStats.tempC) + "°C"
    }

    anchors { top: true; bottom: true; left: true; right: true }
    implicitWidth: 0
    implicitHeight: 0
    visible: WidgetConfig.statsEnabled
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-desktop-stats"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region { item: surface }

    Rectangle {
        id: surface
        width: root.surfaceWidth
        height: root.surfaceHeight
        x: root.resolveX()
        y: root.resolveY()
        radius: 18
        color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.94)
        border.color: WidgetConfig.editMode ? Theme.accent : Theme.surface1
        border.width: WidgetConfig.editMode ? 2 : 1

        Behavior on border.color { ColorAnimation { duration: 140 } }

        Component {
            id: cpuRing
            MetricRingWidget {
                width: root.cardWidth
                height: root.cardHeight
                glyph: "󰍛"
                detail: "CPU"
                value: SystemStats.cpuUsage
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

        Component {
            id: netRing
            MetricRingWidget {
                width: root.cardWidth
                height: root.cardHeight
                glyph: "󰖩"
                detail: root.rateText()
                value: SystemStats.netRxPct
            }
        }

        Component {
            id: netGraph
            MetricGraphWidget {
                width: root.cardWidth
                height: root.cardHeight
                glyph: "󰖩"
                detail: root.rateText()
                value: SystemStats.netRxPct
                history: SystemStats.netRxHistory
            }
        }

        Component {
            id: tempRing
            MetricRingWidget {
                width: root.cardWidth
                height: root.cardHeight
                glyph: "󰃬"
                detail: root.tempText()
                value: SystemStats.tempPct
            }
        }

        Component {
            id: tempGraph
            MetricGraphWidget {
                width: root.cardWidth
                height: root.cardHeight
                glyph: "󰃬"
                detail: root.tempText()
                value: SystemStats.tempPct
                history: SystemStats.tempHistory
            }
        }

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

            Loader {
                visible: WidgetConfig.showNetwork
                width: root.cardWidth
                height: root.cardHeight
                sourceComponent: root.graphMode ? netGraph : netRing
            }

            Loader {
                visible: WidgetConfig.showTemperature
                width: root.cardWidth
                height: root.cardHeight
                sourceComponent: root.graphMode ? tempGraph : tempRing
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: WidgetConfig.editMode
            z: 10
            cursorShape: Qt.SizeAllCursor
            onPressed: root.beginDrag(mouse.x, mouse.y)
            onPositionChanged: root.moveDrag(mouse.x, mouse.y)
            onReleased: root.endDrag()
            onCanceled: root.endDrag()
        }
    }
}
