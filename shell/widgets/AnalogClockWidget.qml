import QtQuick
import Quickshell
import ".."

Item {
    id: root
    implicitWidth: 112
    implicitHeight: 112
    property bool showSeconds: true

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    readonly property real dialSize: Math.min(root.width, root.height) - 6
    readonly property real hoursAngle: (clock.date.getHours() % 12) * 30 + clock.date.getMinutes() * 0.5
    readonly property real minutesAngle: clock.date.getMinutes() * 6 + clock.date.getSeconds() * 0.1
    readonly property real secondsAngle: clock.date.getSeconds() * 6

    Rectangle {
        id: dial
        anchors.centerIn: parent
        width: root.dialSize
        height: root.dialSize
        radius: width / 2
        color: Theme.surface
        border.color: Theme.surface1
        border.width: 1

        Repeater {
            model: 12
            delegate: Item {
                id: tick
                required property int index
                anchors.centerIn: parent
                rotation: tick.index * 30

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.top
                    anchors.bottomMargin: tick.parent.width / 2 - 11
                    width: tick.index % 3 === 0 ? 3 : 2
                    height: tick.index % 3 === 0 ? 8 : 5
                    radius: 1
                    color: tick.index % 3 === 0 ? Theme.fgMuted : Theme.surface1
                }
            }
        }

        Item {
            anchors.centerIn: parent
            rotation: root.hoursAngle
            z: 1
            Behavior on rotation { RotationAnimation { direction: RotationAnimation.Shortest; duration: Theme.motionEnter; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.top
                width: 4
                height: root.dialSize * 0.25
                radius: 2
                color: Theme.fg
            }
        }

        Item {
            anchors.centerIn: parent
            rotation: root.minutesAngle
            z: 2
            Behavior on rotation { RotationAnimation { direction: RotationAnimation.Shortest; duration: Theme.motionEnter; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.top
                width: 3
                height: root.dialSize * 0.35
                radius: 2
                color: Theme.fg
            }
        }

        Item {
            anchors.centerIn: parent
            rotation: root.secondsAngle
            visible: root.showSeconds
            z: 3

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.top
                width: 2
                height: root.dialSize * 0.41
                color: Theme.accent
            }
        }

        Rectangle {
            anchors.centerIn: parent
            width: 7
            height: 7
            radius: 4
            color: Theme.accent
            z: 4
        }
    }
}
