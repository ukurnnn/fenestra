pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

PanelWindow {
    id: root

    readonly property bool topEdge: WidgetConfig.position === "top-left" || WidgetConfig.position === "top-right"
    readonly property bool leftEdge: WidgetConfig.position === "top-left" || WidgetConfig.position === "bottom-left"
    readonly property int count: (WidgetConfig.variant === "clocks" || WidgetConfig.variant === "stats") ? 2 : 4
    readonly property bool column: WidgetConfig.orientation === "column"
    readonly property int cardWidth: 116
    readonly property int cardHeight: 116
    readonly property int gap: 12
    readonly property int pad: 12
    readonly property int gridWidth: root.column ? root.cardWidth
                                                : root.count * root.cardWidth + (root.count - 1) * root.gap
    readonly property int gridHeight: root.column ? root.count * root.cardHeight + (root.count - 1) * root.gap
                                                 : root.cardHeight
    property bool menuOpen: false

    function cycle(list, current) {
        var i = list.indexOf(current)
        return list[(i + 1) % list.length]
    }
    function nextVariant() { WidgetConfig.setVariant(root.cycle(WidgetConfig.variants, WidgetConfig.variant)) }
    function nextOrientation() { WidgetConfig.setOrientation(root.cycle(WidgetConfig.orientations, WidgetConfig.orientation)) }
    function nextPosition() { WidgetConfig.setPosition(root.cycle(WidgetConfig.positions, WidgetConfig.position)) }
    function toggleSeconds() { WidgetConfig.setShowSeconds(!WidgetConfig.showSeconds) }

    anchors {
        top: root.topEdge
        bottom: !root.topEdge
        left: root.leftEdge
        right: !root.leftEdge
    }

    implicitWidth: root.gridWidth + root.pad * 2 + 24
    implicitHeight: root.gridHeight + root.pad * 2 + (root.topEdge ? 64 : 96)
    visible: WidgetConfig.widgetsEnabled
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-desktop-widgets"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region { item: surface }

    Rectangle {
        id: surface
        width: root.gridWidth + root.pad * 2
        height: root.gridHeight + root.pad * 2
        x: root.leftEdge ? 24 : 0
        y: root.topEdge ? 64 : 0
        radius: 18
        color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.94)
        border.color: Theme.surface1
        border.width: 1

        Flow {
            id: widgetGrid
            anchors.centerIn: parent
            width: root.gridWidth
            height: root.gridHeight
            spacing: root.gap
            flow: root.column ? Flow.TopToBottom : Flow.LeftToRight

            DigitalClockWidget {
                width: root.cardWidth
                height: root.cardHeight
                visible: WidgetConfig.variant !== "stats"
                showSeconds: WidgetConfig.showSeconds
            }

            AnalogClockWidget {
                width: root.cardWidth
                height: root.cardHeight
                visible: WidgetConfig.variant !== "stats"
                showSeconds: WidgetConfig.showSeconds
            }

            MetricRingWidget {
                width: root.cardWidth
                height: root.cardHeight
                visible: WidgetConfig.variant !== "clocks"
                glyph: "󰍛"
                detail: "CPU"
                value: SystemStats.cpuUsage
            }

            MetricRingWidget {
                width: root.cardWidth
                height: root.cardHeight
                visible: WidgetConfig.variant !== "clocks"
                glyph: "󰘚"
                detail: SystemStats.ramUsedMb + "/" + SystemStats.ramTotalMb + " MB"
                value: SystemStats.ramUsage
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
                    model: [0, 1, 2, 3]

                    delegate: Rectangle {
                        id: menuButton
                        required property int modelData
                        width: 176
                        height: 26
                        radius: 7
                        color: menuMouse.containsMouse ? Theme.emphasis(false, false, true) : Theme.surface

                        Text {
                            anchors.centerIn: parent
                            text: menuButton.modelData === 0 ? "Вид: " + WidgetConfig.variant
                                : menuButton.modelData === 1 ? "Ряд: " + WidgetConfig.orientation
                                : menuButton.modelData === 2 ? "Угол: " + WidgetConfig.position
                                : "Секунды: " + (WidgetConfig.showSeconds ? "да" : "нет")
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
                                if (menuButton.modelData === 0) root.nextVariant()
                                else if (menuButton.modelData === 1) root.nextOrientation()
                                else if (menuButton.modelData === 2) root.nextPosition()
                                else root.toggleSeconds()
                                root.menuOpen = false
                            }
                        }
                    }
                }
            }
        }
    }
}
