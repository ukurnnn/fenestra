import QtQuick
import ".."

Item {
    id: root
    implicitWidth: 160
    implicitHeight: 116

    property string glyph: "󰍛"
    property string detail: ""
    property real value: 0
    property var history: []

    readonly property color valueColor: root.value > 80 ? Theme.red
                                      : root.value > 50 ? Theme.yellow
                                      : Theme.accent

    Canvas {
        id: plot
        anchors.fill: parent

        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)

            const left = 6
            const right = width - 6
            const top = 26
            const bottom = height - 18
            const span = right - left

            ctx.strokeStyle = Theme.surface1
            ctx.lineWidth = 1
            for (let i = 0; i <= 2; i++) {
                const y = top + (bottom - top) * i / 2
                ctx.beginPath()
                ctx.moveTo(left, y)
                ctx.lineTo(right, y)
                ctx.stroke()
            }

            const samples = root.history.length
            if (samples < 2) return

            const points = []
            for (let i = 0; i < samples; i++) {
                const pct = Math.max(0, Math.min(100, root.history[i])) / 100
                points.push({ x: left + span * i / (samples - 1), y: bottom - (bottom - top) * pct })
            }

            ctx.beginPath()
            ctx.moveTo(points[0].x, bottom)
            for (const p of points) ctx.lineTo(p.x, p.y)
            ctx.lineTo(points[points.length - 1].x, bottom)
            ctx.closePath()
            ctx.fillStyle = Qt.rgba(root.valueColor.r, root.valueColor.g, root.valueColor.b, 0.22)
            ctx.fill()

            ctx.beginPath()
            ctx.moveTo(points[0].x, points[0].y)
            for (const p of points) ctx.lineTo(p.x, p.y)
            ctx.strokeStyle = root.valueColor
            ctx.lineWidth = 2
            ctx.lineJoin = "round"
            ctx.stroke()
        }
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.top: parent.top
        anchors.topMargin: 5
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.glyph
            color: root.valueColor
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)}

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(root.value) + "%"
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((17) * FontConfig.scale)
            font.bold: true
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        text: root.detail
        visible: root.detail !== ""
        color: Theme.fgMuted
        font.family: FontConfig.family
        font.pixelSize: Math.round((9) * FontConfig.scale)}

    onValueChanged: plot.requestPaint()
    onHistoryChanged: plot.requestPaint()
    Component.onCompleted: plot.requestPaint()

    Connections {
        target: Theme
        function onMatugenColorsChanged() { plot.requestPaint() }
    }
}
