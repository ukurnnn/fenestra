import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PopupWindow {
    id: root

    anchor.window: panelWindow
    anchor.rect.x: anchorItem && panelWindow
        ? Math.max(8, Math.min(panelWindow.width - width - 8,
            anchorItem.mapToItem(panelWindow.contentItem, 0, 0).x + anchorItem.width / 2 - width / 2))
        : (panelWindow ? (panelWindow.width - width) / 2 : 0)
    anchor.rect.y: 48
    anchor.rect.width: 1
    anchor.rect.height: 1

    implicitWidth: 280
    implicitHeight: 148
    visible: false
    color: "transparent"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? card : null; radius: card.radius }
    }

    property var panelWindow: null
    property var anchorItem: null
    property var monitor: null

    function drawSparkline(canvas, history, color) {
        var ctx = canvas.getContext("2d")
        ctx.clearRect(0, 0, canvas.width, canvas.height)
        if (!history || history.length < 2) return
        ctx.strokeStyle = color
        ctx.lineWidth = 1.5
        ctx.lineJoin = "round"
        ctx.beginPath()
        for (var i = 0; i < history.length; i++) {
            var x = 1 + i / Math.max(1, history.length - 1) * (canvas.width - 2)
            var v = Math.max(0, Math.min(100, Number(history[i]) || 0))
            var y = canvas.height - 1 - v / 100 * (canvas.height - 2)
            if (i === 0) ctx.moveTo(x, y)
            else ctx.lineTo(x, y)
        }
        ctx.stroke()
    }

    Connections {
        target: monitor
        function onCpuHistoryChanged() { cpuCanvas.requestPaint() }
        function onRamHistoryChanged() { ramCanvas.requestPaint() }
    }

    onMonitorChanged: {
        cpuCanvas.requestPaint()
        ramCanvas.requestPaint()
    }

    CloseHandler { target: root }

    GlassSurface {
        id: card
        anchors.fill: parent
        radius: 16
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        elevated: true
        highlight: true
        opacity: root.visible ? 1 : 0
        scale: root.visible ? 1 : 0.97
        transformOrigin: Item.Top

        Behavior on opacity { NumberAnimation { duration: 180 } }
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent; onClicked: {} }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "󰍛"
                    color: Theme.accent
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 15
                }
                Text {
                    Layout.fillWidth: true
                    text: "Система"
                    color: Theme.fg
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 13
                    font.bold: true
                }
                Text {
                    text: "60 с"
                    color: Theme.fgMuted
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "CPU"
                    color: Theme.fgMuted
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                }
                Text {
                    Layout.minimumWidth: 34
                    text: Math.round(monitor ? monitor.cpuUsage : 0) + "%"
                    color: Theme.fg
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    horizontalAlignment: Text.AlignRight
                }
                Canvas {
                    id: cpuCanvas
                    Layout.fillWidth: true
                    height: 32
                    onPaint: root.drawSparkline(cpuCanvas, monitor ? monitor.cpuHistory : [], Theme.accent)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "RAM"
                    color: Theme.fgMuted
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                }
                Text {
                    Layout.minimumWidth: 34
                    text: Math.round(monitor ? monitor.ramUsage : 0) + "%"
                    color: Theme.fg
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    horizontalAlignment: Text.AlignRight
                }
                Canvas {
                    id: ramCanvas
                    Layout.fillWidth: true
                    height: 32
                    onPaint: root.drawSparkline(ramCanvas, monitor ? monitor.ramHistory : [], Theme.accent2)
                }
            }
        }
    }
}
