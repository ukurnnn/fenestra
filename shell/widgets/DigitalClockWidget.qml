pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import ".."

Item {
    id: root
    implicitWidth: 220 * FontConfig.scale
    implicitHeight: 84 * FontConfig.scale
    property bool showSeconds: true
    property color readingFill: Theme.bg

    SystemClock {
        id: clock
        precision: root.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    Column {
        id: stack
        width: parent.width
        anchors.verticalCenter: parent.verticalCenter

        Item {
            width: stack.width
            height: timeText.implicitHeight

            Text {
                id: timeText
                text: I18n.time(clock.date)
                color: Theme.readableInk(Theme.fg, root.readingFill)
                font.family: FontConfig.family
                font.pixelSize: Math.round(54 * FontConfig.scale)
                font.weight: Font.DemiBold
                font.letterSpacing: -2 * FontConfig.scale
                font.features: ({ "tnum": 1 })
            }
            Text {
                anchors.left: timeText.right
                anchors.leftMargin: 3 * FontConfig.scale
                anchors.baseline: timeText.baseline
                visible: root.showSeconds
                text: ":" + I18n.pad2(clock.date.getSeconds())
                color: Theme.readableInk(Theme.accent, root.readingFill)
                font.family: FontConfig.family
                font.pixelSize: Math.round(20 * FontConfig.scale)
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
            }
        }

        Text {
            text: I18n.dateFull(clock.date)
            color: Theme.readableInk(Theme.fgMuted, root.readingFill)
            font.family: FontConfig.family
            font.pixelSize: Math.round(14 * FontConfig.scale)
            font.weight: Font.Medium
        }
    }
}
