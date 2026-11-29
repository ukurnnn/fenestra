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
    readonly property int baseSurfaceWidth: root.gridWidth + root.pad * 2
    readonly property int baseSurfaceHeight: root.gridHeight + root.pad * 2
    readonly property real maxFitScale: root.width > 0 && root.height > 0 ? Math.min(
        (root.width - root.leftReserve - root.rightReserve) / root.baseSurfaceWidth,
        (root.height - root.topReserve - root.bottomReserve) / root.baseSurfaceHeight) : 1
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

    function beginResize(corner, mx, my) {
        root.resizing = true
        root.resizeCorner = corner
        root.resizeStartScale = WidgetConfig.statsScale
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
        var next = Math.max(0.7, Math.min(1.8, root.resizeStartScale + change))
        WidgetConfig.previewScale("stats", next)
    }
    function endResize() {
        if (!root.resizing) return
        root.resizing = false
        WidgetConfig.setStatsScale(WidgetConfig.statsScale)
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

        Component {
            id: netRing
            MetricRingWidget {
                width: root.cardWidth
                height: root.cardHeight
                glyph: "󰖩"
                detail: root.rateText()
                value: SystemStats.netRxPct
                animationsEnabled: WidgetConfig.statsEnabled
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
                animationsEnabled: WidgetConfig.statsEnabled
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

        Item {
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
                    onPressed: root.beginResize(resizeHandle.modelData, mouse.x, mouse.y)
                    onPositionChanged: root.moveResize(mouse.x, mouse.y)
                    onReleased: root.endResize()
                    onCanceled: root.endResize()
                }
            }
        }
    }
}
