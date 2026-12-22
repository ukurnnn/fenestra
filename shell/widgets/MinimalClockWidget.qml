pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import ".."

// Bare desktop type. A contrasting one-pixel keyline around the glyphs stays
// readable on patches of mixed wallpaper; no full-size blur layer or opacity
// animation is needed each minute. It does not sample the user's screen.
Item {
    id: root
    implicitWidth: 352 * unit
    implicitHeight: 132 * unit
    property bool alignRight: false
    property bool showSeconds: true
    property real uiScale: 1
    readonly property real unit: uiScale * FontConfig.scale
    readonly property color ink: Theme.readableInk(Theme.fg, Theme.bg)
    readonly property color keyline: Theme.glassTint(Theme.readableInk(Theme.bg, root.ink), 0.88)
    readonly property alias maskArea: textBlock

    SystemClock {
        id: clock
        precision: root.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    Item {
        id: textBlock
        // Actual painted group, not the width of the transparent desktop tile:
        // clicks beside either alignment pass through.
        width: Math.max(timeLine.width, dateText.implicitWidth)
        height: timeLine.height + dateText.implicitHeight
        x: root.alignRight ? root.width - width : 0
        anchors.verticalCenter: parent.verticalCenter

        Item {
            id: timeLine
            width: timeText.implicitWidth + (root.showSeconds ? secondsText.implicitWidth + 3 * root.unit : 0)
            height: timeText.implicitHeight
            x: root.alignRight ? textBlock.width - width : 0

            Text {
                id: timeText
                text: I18n.time(clock.date)
                color: root.ink
                style: Text.Outline
                styleColor: root.keyline
                font.family: FontConfig.family
                font.pixelSize: Math.max(1, Math.round(76 * root.unit))
                font.weight: Font.DemiBold
                font.letterSpacing: -3 * root.unit
                font.features: ({ "tnum": 1 })
            }
            Text {
                id: secondsText
                anchors.left: timeText.right
                anchors.leftMargin: 3 * root.unit
                anchors.baseline: timeText.baseline
                visible: root.showSeconds
                text: ":" + I18n.pad2(clock.date.getSeconds())
                color: root.ink
                style: Text.Outline
                styleColor: root.keyline
                font.family: FontConfig.family
                font.pixelSize: Math.max(1, Math.round(27 * root.unit))
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
            }
        }
        Text {
            id: dateText
            anchors.top: timeLine.bottom
            x: root.alignRight ? textBlock.width - width : 0
            text: I18n.dateFull(clock.date)
            color: root.ink
            style: Text.Outline
            styleColor: root.keyline
            font.family: FontConfig.family
            font.pixelSize: Math.max(1, Math.round(17 * root.unit))
            font.weight: Font.Medium
        }
    }
}
