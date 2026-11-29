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

    }
}
