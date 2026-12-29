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
    property color accentColor: Theme.accent
    readonly property bool centered: Theme.materialActive || Theme.glassEnabled

    readonly property SystemClock clock: showSeconds ? DisplayClocks.seconds : DisplayClocks.minutes
    readonly property date now: clock.date

    Column {
        id: stack
        width: parent.width
        anchors.verticalCenter: parent.verticalCenter

        Item {
            width: timeText.implicitWidth + (root.showSeconds ? secondsText.implicitWidth + 3 * FontConfig.scale : 0)
            x: root.centered ? (stack.width - width) / 2 : 0
            height: timeText.implicitHeight

            Text {
                id: timeText
                text: I18n.time(root.now)
                color: Theme.readableInk(Theme.materialActive ? root.accentColor : Theme.fg, root.readingFill)
                font.family: FontConfig.family
                font.pixelSize: Math.round(54 * FontConfig.scale)
                font.weight: Font.DemiBold
                font.letterSpacing: -2 * FontConfig.scale
                font.features: ({ "tnum": 1 })
            }
            Text {
                id: secondsText
                anchors.left: timeText.right
                anchors.leftMargin: 3 * FontConfig.scale
                anchors.baseline: timeText.baseline
                visible: root.showSeconds
                text: ":" + I18n.pad2(root.now.getSeconds())
                color: Theme.readableInk(root.accentColor, root.readingFill)
                font.family: FontConfig.family
                font.pixelSize: Math.round(20 * FontConfig.scale)
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
            }
        }

        Text {
            width: stack.width
            horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
            text: I18n.dateFull(root.now)
            color: Theme.readableInk(Theme.fgMuted, root.readingFill)
            font.family: FontConfig.family
            font.pixelSize: Math.round(14 * FontConfig.scale)
            font.weight: Font.Medium
        }
    }
}
