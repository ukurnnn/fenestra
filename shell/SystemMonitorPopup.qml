import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

BarPopupWindow {
    id: root
    WlrLayershell.namespace: "quickshell-systemmonitorpopup"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? card : null; radius: card.radius }
    }


    function drawSparkline(canvas, history, color) {
        var ctx = canvas.getContext("2d")
        ctx.clearRect(0, 0, canvas.width, canvas.height)
        if (!history || history.length < 2) return
        ctx.strokeStyle = color
        ctx.lineWidth = 1.5
        ctx.lineJoin = "round"
        ctx.beginPath()
        for (let i = 0; i < history.length; i++) {
            let x = 1 + i / Math.max(1, history.length - 1) * (canvas.width - 2)
            let v = Math.max(0, Math.min(100, Number(history[i]) || 0))
            let y = canvas.height - 1 - v / 100 * (canvas.height - 2)
            if (i === 0) ctx.moveTo(x, y)
            else ctx.lineTo(x, y)
        }
        ctx.stroke()
    }

    function repaint() {
        if (!visible || closing) return
        cpuCanvas.requestPaint()
        ramCanvas.requestPaint()
        if (SystemStats.tempAvailable) tempCanvas.requestPaint()
    }

    onVisibleChanged: if (visible) Qt.callLater(repaint)
    Connections {
        enabled: root.visible && !root.closing
        target: SystemStats
        function onCpuHistoryChanged() { cpuCanvas.requestPaint() }
        function onRamHistoryChanged() { ramCanvas.requestPaint() }
        function onTempHistoryChanged() { if (SystemStats.tempAvailable) tempCanvas.requestPaint() }
    }
    Connections {
        enabled: root.visible && !root.closing
        target: Theme
        function onAccentChanged() { cpuCanvas.requestPaint() }
        function onAccent2Changed() { ramCanvas.requestPaint() }
        function onOrangeChanged() { if (SystemStats.tempAvailable) tempCanvas.requestPaint() }
    }

    CloseHandler { target: root }

    BarPopupSurface {
        id: card
        host: root
        preferredWidth: 280
        preferredHeight: contentColumn.implicitHeight + 2 * Theme.popupInset

        MouseArea { anchors.fill: parent; onClicked: {} }

        Flickable {
            id: graphs
            anchors.fill: parent
            anchors.margins: Theme.popupInset
            contentHeight: contentColumn.implicitHeight
            contentWidth: width
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: contentColumn
                width: graphs.width
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "󰍛"
                        color: Theme.accent
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((15) * FontConfig.scale)}
                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("Система", "System")
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((13) * FontConfig.scale)
                        font.bold: true
                    }
                    Text {
                        text: I18n.t("60 с", "60 s")
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((10) * FontConfig.scale)}
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.preferredWidth: Math.round(44 * FontConfig.scale)
                        text: "CPU"
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((11) * FontConfig.scale)}
                    Text {
                        Layout.preferredWidth: Math.round(42 * FontConfig.scale)
                        text: Math.round(SystemStats.cpuUsage) + "%"
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((11) * FontConfig.scale)
                        horizontalAlignment: Text.AlignRight
                    }
                    Canvas {
                        id: cpuCanvas
                        Layout.fillWidth: true
                        implicitHeight: 32
                        onPaint: root.drawSparkline(cpuCanvas, SystemStats.cpuHistory, Theme.accent)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.preferredWidth: Math.round(44 * FontConfig.scale)
                        text: "RAM"
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((11) * FontConfig.scale)}
                    Text {
                        Layout.preferredWidth: Math.round(42 * FontConfig.scale)
                        text: Math.round(SystemStats.ramUsage) + "%"
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((11) * FontConfig.scale)
                        horizontalAlignment: Text.AlignRight
                    }
                    Canvas {
                        id: ramCanvas
                        Layout.fillWidth: true
                        implicitHeight: 32
                        onPaint: root.drawSparkline(ramCanvas, SystemStats.ramHistory, Theme.accent2)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    visible: SystemStats.tempAvailable

                    Text {
                        Layout.preferredWidth: Math.round(44 * FontConfig.scale)
                        text: I18n.t("Темп.", "Temp.")
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((11) * FontConfig.scale)}
                    Text {
                        Layout.preferredWidth: Math.round(42 * FontConfig.scale)
                        text: Math.round(SystemStats.cpuTemp) + "°C"
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((11) * FontConfig.scale)
                        horizontalAlignment: Text.AlignRight
                    }
                    Canvas {
                        id: tempCanvas
                        Layout.fillWidth: true
                        implicitHeight: 32
                        onPaint: root.drawSparkline(tempCanvas, SystemStats.tempHistory, Theme.orange)
                    }
                }
            }
        }
    }
}
