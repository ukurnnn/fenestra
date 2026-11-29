import QtQuick
import ".."

Item {
    id: root
    implicitWidth: 112
    implicitHeight: 112

    property string glyph: "󰍛"
    property string detail: ""
    property real value: 0

    readonly property color valueColor: root.value > 80 ? Theme.red
                                      : root.value > 50 ? Theme.yellow
                                      : Theme.accent

    Canvas {
        id: arc
        anchors.fill: parent

        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var cx = width / 2
            var cy = height / 2
            var r = Math.min(width, height) / 2 - 8
            var progress = Math.max(0, Math.min(100, root.value)) / 100

            ctx.lineWidth = 7
            ctx.lineCap = "round"
            ctx.strokeStyle = Theme.surface1
            ctx.beginPath()
            ctx.arc(cx, cy, r, 0, Math.PI * 2)
            ctx.stroke()

            if (progress > 0) {
                ctx.strokeStyle = root.valueColor
                ctx.beginPath()
                ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * progress)
                ctx.stroke()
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
            text: Math.round(root.value) + "%"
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

    onValueChanged: arc.requestPaint()
    Component.onCompleted: arc.requestPaint()

    Connections {
        target: Theme
        function onMatugenColorsChanged() { arc.requestPaint() }
    }
}
