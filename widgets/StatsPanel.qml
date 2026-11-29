pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

PanelWindow {
    id: root

    readonly property bool graphMode: WidgetConfig.statsMode === "graph"
    readonly property bool topEdge: WidgetConfig.statsPosition === "top-left" || WidgetConfig.statsPosition === "top-right"
    readonly property bool leftEdge: WidgetConfig.statsPosition === "top-left" || WidgetConfig.statsPosition === "bottom-left"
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

    function rateText() {
        if (SystemStats.netRxBps >= 1048576) return (SystemStats.netRxBps / 1048576).toFixed(1) + " MB/s"
        return Math.round(SystemStats.netRxBps / 1024) + " KB/s"
    }
    function tempText() {
        return SystemStats.tempC < 0 ? "—" : Math.round(SystemStats.tempC) + "°C"
    }

    anchors {
        top: root.topEdge
        bottom: !root.topEdge
        left: root.leftEdge
        right: !root.leftEdge
    }
    implicitWidth: root.surfaceWidth + (root.leftEdge ? 24 : 0)
    implicitHeight: root.surfaceHeight + (root.topEdge ? 64 : 96)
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
        x: root.leftEdge ? 24 : 0
        y: root.topEdge ? 64 : 0
        radius: 18
        color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.94)
        border.color: Theme.surface1
        border.width: 1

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
    }
}
