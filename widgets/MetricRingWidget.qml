import QtQuick
import QtQuick.Shapes
import ".."

Item {
    id: root
    implicitWidth: 112
    implicitHeight: 112

    property string glyph: "󰍛"
    property string detail: ""
    property real value: 0
    property real animatedValue: 0
    property bool animationsEnabled: true
    property bool ready: false
    property real animationFrom: 0
    property real animationTo: 0
    property real animationStart: 0
    property int duration: 1000
    property int frameInterval: 33

    readonly property real shownValue: Math.max(0, Math.min(100, root.animatedValue))
    readonly property color valueColor: root.shownValue > 80 ? Theme.red
                                       : root.shownValue > 50 ? Theme.yellow
                                       : Theme.accent

    Component.onCompleted: {
        root.animatedValue = root.value
        root.ready = true
    }
    onValueChanged: {
        if (!root.ready || !root.animationsEnabled || !root.visible) {
            root.animatedValue = root.value
            return
        }
        root.animationFrom = root.animatedValue
        root.animationTo = root.value
        root.animationStart = Date.now()
    }

    // PathAngleArc regenerates its geometry on every change, so cap updates at ~30 fps.
    Timer {
        interval: root.frameInterval
        repeat: true
        running: root.ready && root.animationsEnabled && root.visible &&
                 Math.abs(root.animatedValue - root.value) > 0.01
        onTriggered: {
            var t = Math.min(1, (Date.now() - root.animationStart) / root.duration)
            var eased = t * t * t * (t * (t * 6 - 15) + 10)
            root.animatedValue = root.animationFrom + (root.animationTo - root.animationFrom) * eased
        }
    }

    Shape {
        anchors.fill: parent
        antialiasing: true

        ShapePath {
            strokeWidth: 7
            strokeColor: Theme.surface1
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: Math.min(root.width, root.height) / 2 - 8
                radiusY: radiusX
                startAngle: 0
                sweepAngle: 360
            }
        }

        ShapePath {
            strokeWidth: root.shownValue > 0.01 ? 7 : 0
            strokeColor: root.valueColor
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            Behavior on strokeColor { ColorAnimation { duration: 260; easing.type: Easing.OutCubic } }

            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: Math.min(root.width, root.height) / 2 - 8
                radiusY: radiusX
                startAngle: -90
                sweepAngle: root.shownValue * 3.6
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 1

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.glyph
            color: root.valueColor
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 14
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Math.round(root.shownValue) + "%"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 18
            font.bold: true
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.detail
            visible: root.detail !== ""
            color: Theme.fgMuted
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 9
        }
    }
}
