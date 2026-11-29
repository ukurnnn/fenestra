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
    readonly property int cardWidth: root.graphMode ? 160 : 116
    readonly property int cardHeight: 116
    readonly property int gap: 12
    readonly property int pad: 12
    readonly property int gridWidth: root.column ? root.cardWidth : root.cardWidth * 2 + root.gap
    readonly property int gridHeight: root.column ? root.cardHeight * 2 + root.gap : root.cardHeight
    readonly property int surfaceWidth: root.gridWidth + root.pad * 2
    readonly property int surfaceHeight: root.gridHeight + root.pad * 2
    property bool menuOpen: false

    function cycle(list, current) {
        const i = list.indexOf(current)
        return list[(i + 1) % list.length]
    }
    function nextMode() { WidgetConfig.setStatsMode(root.cycle(WidgetConfig.statsModes, WidgetConfig.statsMode)) }
    function nextOrientation() { WidgetConfig.setStatsOrientation(root.cycle(WidgetConfig.orientations, WidgetConfig.statsOrientation)) }
    function nextPosition() { WidgetConfig.setStatsPosition(root.cycle(WidgetConfig.positions, WidgetConfig.statsPosition)) }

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

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: root.menuOpen = !root.menuOpen
            z: 5
        }

        Rectangle {
            visible: root.menuOpen
            anchors.fill: parent
            z: 10
            radius: 18
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.97)
            border.color: Theme.accent
            border.width: 1

            Column {
                anchors.centerIn: parent
                spacing: 4

                Repeater {
                    model: [0, 1, 2]

                    delegate: Rectangle {
                        id: menuButton
                        required property int modelData
                        width: Math.max(140, surface.width - 24)
                        height: 26
                        radius: 7
                        color: menuMouse.containsMouse ? Theme.emphasis(false, false, true) : Theme.surface

                        Text {
                            anchors.centerIn: parent
                            text: menuButton.modelData === 0 ? "Вид: " + (root.graphMode ? "график" : "кольца")
                                : menuButton.modelData === 1 ? "Ряд: " + WidgetConfig.statsOrientation
                                : "Угол: " + WidgetConfig.statsPosition
                            color: Theme.fg
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 10
                        }

                        MouseArea {
                            id: menuMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (menuButton.modelData === 0) root.nextMode()
                                else if (menuButton.modelData === 1) root.nextOrientation()
                                else root.nextPosition()
                                root.menuOpen = false
                            }
                        }
                    }
                }
            }
        }
    }
}
