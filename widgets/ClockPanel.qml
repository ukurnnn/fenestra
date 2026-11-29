pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

PanelWindow {
    id: root

    readonly property bool topEdge: WidgetConfig.clockPosition === "top-left" || WidgetConfig.clockPosition === "top-right"
    readonly property bool leftEdge: WidgetConfig.clockPosition === "top-left" || WidgetConfig.clockPosition === "bottom-left"
    readonly property int cardWidth: WidgetConfig.clockStyle === "analog" ? 120 : 184
    readonly property int cardHeight: WidgetConfig.clockStyle === "analog" ? 120 : 112
    readonly property int pad: 12
    readonly property int surfaceWidth: root.cardWidth + root.pad * 2
    readonly property int surfaceHeight: root.cardHeight + root.pad * 2
    property bool menuOpen: false

    function cycle(list, current) {
        const i = list.indexOf(current)
        return list[(i + 1) % list.length]
    }
    function nextStyle() { WidgetConfig.setClockStyle(root.cycle(WidgetConfig.clockStyles, WidgetConfig.clockStyle)) }
    function nextPosition() { WidgetConfig.setClockPosition(root.cycle(WidgetConfig.positions, WidgetConfig.clockPosition)) }
    function toggleSeconds() { WidgetConfig.setClockShowSeconds(!WidgetConfig.clockShowSeconds) }

    anchors {
        top: root.topEdge
        bottom: !root.topEdge
        left: root.leftEdge
        right: !root.leftEdge
    }
    implicitWidth: root.surfaceWidth + (root.leftEdge ? 24 : 0)
    implicitHeight: root.surfaceHeight + (root.topEdge ? 64 : 96)
    visible: WidgetConfig.clocksEnabled
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-desktop-clock"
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
            id: digitalClock
            DigitalClockWidget {
                width: root.cardWidth
                height: root.cardHeight
                showSeconds: WidgetConfig.clockShowSeconds
            }
        }

        Component {
            id: analogClock
            AnalogClockWidget {
                width: root.cardWidth
                height: root.cardHeight
                showSeconds: WidgetConfig.clockShowSeconds
            }
        }

        Loader {
            anchors.centerIn: parent
            sourceComponent: WidgetConfig.clockStyle === "analog" ? analogClock : digitalClock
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
                        width: Math.max(116, surface.width - 24)
                        height: 26
                        radius: 7
                        color: menuMouse.containsMouse ? Theme.emphasis(false, false, true) : Theme.surface

                        Text {
                            anchors.centerIn: parent
                            text: menuButton.modelData === 0 ? "Часы: " + (WidgetConfig.clockStyle === "analog" ? "круглые" : "обычные")
                                : menuButton.modelData === 1 ? "Угол: " + WidgetConfig.clockPosition
                                : "Секунды: " + (WidgetConfig.clockShowSeconds ? "да" : "нет")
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
                                if (menuButton.modelData === 0) root.nextStyle()
                                else if (menuButton.modelData === 1) root.nextPosition()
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
