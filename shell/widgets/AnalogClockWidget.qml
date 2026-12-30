pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import ".."

Item {
    id: root
    implicitWidth: 232 * FontConfig.scale
    implicitHeight: 104 * FontConfig.scale
    property bool showSeconds: true
    property color readingFill: Theme.bg
    property color accentColor: Theme.accent
    readonly property color ink: Theme.readableInk(Theme.fg, root.readingFill)
    readonly property color secondary: Theme.readableInk(Theme.fgMuted, root.readingFill)
    readonly property color accent: Theme.readableInk(root.accentColor, root.readingFill)

    readonly property SystemClock clock: showSeconds ? DisplayClocks.seconds : DisplayClocks.minutes
    readonly property date now: clock.date

    // One face on the plate, not a second bordered card inside it. The four
    // cardinal numbers give the smaller eight indices a clear spatial anchor.
    Item {
        id: dial
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(root.height, 104 * FontConfig.scale)
        height: width

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            visible: Theme.materialActive || Theme.glassEnabled
            // Tone the dial towards the plate, not its ink. A light
            // scrim on dark glass (or the reverse) could lower contrast
            // exactly where the small cardinal numbers are painted.
            color: {
                const level = Theme.luminance(root.readingFill)
                // Near the black/white ink crossover both polarities can
                // pass; keep the backing unchanged in that narrow interval.
                if (level > 0.16 && level < 0.21) return "transparent"
                return Theme.glassTint(level > 0.179 ? "#ffffff" : "#000000",
                    Theme.materialActive ? 0.18 : 0.09)
            }
            border.width: 1
            border.color: Theme.glassTint(root.ink, 0.14)
        }

        Repeater {
            model: 12
            Item {
                id: mark
                required property int index
                anchors.fill: parent
                rotation: index * 30
                visible: index % 3 !== 0

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: dial.height * 0.055
                    width: 2 * FontConfig.scale
                    height: 5 * FontConfig.scale
                    radius: width / 2
                    color: root.secondary
                }
            }
        }

        Repeater {
            model: 4
            Text {
                required property int index
                text: index === 0 ? "12" : String(index * 3)
                color: root.ink
                font.family: FontConfig.family
                font.pixelSize: Math.round(13 * FontConfig.scale)
                font.weight: Font.DemiBold
                x: dial.width * (0.5 + 0.404 * Math.sin(index * Math.PI / 2)) - width / 2
                y: dial.height * (0.5 - 0.404 * Math.cos(index * Math.PI / 2)) - height / 2
            }
        }

        component Hand: Item {
            id: hand
            required property real length
            required property real thickness
            required property color ink
            property real tail: 0

            anchors.fill: parent
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: hand.height / 2 - hand.length
                width: hand.thickness
                height: hand.length + hand.tail
                radius: width / 2
                color: hand.ink
            }
        }
        Hand {
            rotation: (root.now.getHours() % 12) * 30 + root.now.getMinutes() / 2
            length: dial.width * 0.23
            thickness: 5 * FontConfig.scale
            ink: root.ink
        }
        Hand {
            rotation: root.now.getMinutes() * 6 + (root.showSeconds ? root.now.getSeconds() / 10 : 0)
            length: dial.width * 0.33
            thickness: 3 * FontConfig.scale
            ink: root.ink
        }
        Hand {
            rotation: root.now.getSeconds() * 6
            visible: root.showSeconds
            length: dial.width * 0.40
            tail: dial.width * 0.09
            thickness: Math.max(1, 1.5 * FontConfig.scale)
            ink: root.accent
        }
        Rectangle {
            anchors.centerIn: parent
            width: 6 * FontConfig.scale
            height: width
            radius: width / 2
            color: root.showSeconds ? root.accent : root.ink
        }
    }

    Column {
        anchors.left: dial.right
        anchors.leftMargin: 20 * FontConfig.scale
        anchors.verticalCenter: parent.verticalCenter

        Text {
            text: I18n.weekdaysFull[root.now.getDay()]
            color: root.secondary
            font.family: FontConfig.family
            font.pixelSize: Math.round(13 * FontConfig.scale)
            font.weight: Font.Medium
        }
        Text {
            text: String(root.now.getDate())
            color: Theme.materialActive ? root.accent : root.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round(38 * FontConfig.scale)
            font.weight: Font.DemiBold
            font.letterSpacing: -1 * FontConfig.scale
            font.features: ({ "tnum": 1 })
        }
        Text {
            text: I18n.monthsGenitive[root.now.getMonth()]
            color: root.secondary
            font.family: FontConfig.family
            font.pixelSize: Math.round(13 * FontConfig.scale)
            font.weight: Font.Medium
        }
    }
}
