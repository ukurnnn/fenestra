pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PopupWindow {
    id: root

    anchor.window: panelWindow
    anchor.gravity: BarConfig.effectivePosition === "right" ? Edges.Bottom | Edges.Left
                    : BarConfig.effectivePosition === "bottom" ? Edges.Top | Edges.Right : Edges.Bottom | Edges.Right
    anchor.rect.x: BarConfig.effectivePosition === "left" ? (panelWindow?.width || 0)
                   : BarConfig.effectivePosition === "right" ? 0
                   : (anchorItem && panelWindow
        ? Math.max(8, Math.min(panelWindow.width - width - 8,
            anchorItem.mapToItem(panelWindow.contentItem, 0, 0).x + anchorItem.width / 2 - width / 2))
        : (panelWindow ? (panelWindow.width - width) / 2 : 0))
    anchor.rect.y: BarConfig.vertical ? Math.max(0, Math.min((panelWindow?.height || 0) - height,
        anchorItem && panelWindow ? anchorItem.mapToItem(panelWindow.contentItem, 0, 0).y : 0))
        : BarConfig.effectivePosition === "bottom" ? 0 : (panelWindow?.height || 48)
    anchor.rect.width: 1
    anchor.rect.height: 1

    implicitWidth: 360
    implicitHeight: Math.min(contentCol.implicitHeight + 28, 460)
    visible: false
    color: "transparent"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? card : null; radius: card.radius }
    }

    property var panelWindow: null
    property var anchorItem: null
    property string connType: "none"
    property string ssid: ""
    property int signal: -1
    property string device: ""
    property string ipAddr: ""
    property var wifiNetworks: []
    property bool scanning: false
    property bool wifiEnabled: true
    readonly property bool toolAvailable: Dependencies.available("network")

    property double rxBytes: -1
    property double txBytes: -1
    property double rxSpeed: 0
    property double txSpeed: 0
    property var rxHistory: []
    property var txHistory: []
    property int speedSamples: 24

    function formatSpeed(bytesPerSec) {
        var b = Math.max(0, Number(bytesPerSec) || 0)
        var units = [I18n.t("Б/с", "B/s"), I18n.t("КиБ/с", "KiB/s"), I18n.t("МиБ/с", "MiB/s"), I18n.t("ГиБ/с", "GiB/s")]
        var i = 0
        while (b >= 1024 && i < units.length - 1) { b /= 1024; i++ }
        var digits = i === 0 ? 0 : (b >= 100 ? 0 : (b >= 10 ? 1 : 2))
        return b.toFixed(digits) + " " + units[i]
    }

    function pushSpeedSample(rx, tx) {
        var rxh = (rxHistory || []).slice(- (speedSamples - 1))
        var txh = (txHistory || []).slice(- (speedSamples - 1))
        rxh.push(Math.max(0, rx))
        txh.push(Math.max(0, tx))
        while (rxh.length < speedSamples) rxh.unshift(0)
        while (txh.length < speedSamples) txh.unshift(0)
        rxHistory = rxh
        txHistory = txh
    }

    IpcHandler {
        target: "networkpopup"
        function toggle(): void { root.visible = !root.visible }
    }

    function signalIcon(sig) {
        if (sig >= 75) return "󰤨"
        if (sig >= 50) return "󰤥"
        if (sig >= 25) return "󰤢"
        if (sig >= 0) return "󰤟"
        return "󰤯"
    }

    function refresh() {
        if (!root.toolAvailable) { root.scanning = false; return }
        statusProc.running = true
        scanProc.running = true
        root.scanning = true
    }

    onVisibleChanged: {
        if (visible) {
            root.rxBytes = -1; root.txBytes = -1; root.rxSpeed = 0; root.txSpeed = 0
            root.rxHistory = []; root.txHistory = []
            if (root.toolAvailable) {
                refresh()
                speedProc.running = true
            }
        }
    }

    Process {
        id: statusProc
        command: ["bash", "-c",
            "nmcli -t -f TYPE,DEVICE,CONNECTION,STATE dev status | awk -F: '$4==\"connected\"{print $1\":\"$2\":\"$3; exit}'; " +
            "echo '---'; " +
            "nmcli -t -f IN-USE,SIGNAL dev wifi list --rescan no 2>/dev/null | awk -F: '$1==\"*\"{print $2; exit}'; " +
            "echo '---'; " +
            "ip -4 -o addr show scope global 2>/dev/null | awk '{print $4; exit}'; " +
            "echo '---'; " +
            "nmcli -t -f WIFI g 2>/dev/null | head -n 1"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var parts = this.text.split("---")
                var line = ((parts[0] || "").trim().split("\n")[0] || "").trim()
                var sigLine = ((parts[1] || "").trim().split("\n")[0] || "").trim()
                root.ipAddr = ((parts[2] || "").trim().split("\n")[0] || "").trim()
                var wifiState = ((parts[3] || "").trim().split("\n")[0] || "").toLowerCase()
                if (wifiState.indexOf("disabled") !== -1 || wifiState === "off") root.wifiEnabled = false
                else if (wifiState.indexOf("enabled") !== -1 || wifiState === "on") root.wifiEnabled = true
                root.signal = (sigLine !== "" && !isNaN(parseInt(sigLine))) ? parseInt(sigLine) : -1

                if (line === "") {
                    root.connType = "none"
                    root.device = ""
                    root.ssid = ""
                    return
                }
                var p = line.split(":")
                var type = p[0] || ""
                root.device = p[1] || ""
                if (type.indexOf("wifi") !== -1) {
                    root.connType = "wifi"
                    root.ssid = p[2] || ""
                } else if (type.indexOf("ethernet") !== -1) {
                    root.connType = "ethernet"
                    root.ssid = ""
                } else {
                    root.connType = "other"
                    root.ssid = p[2] || ""
                }
            }
        }
    }

    Process {
        id: scanProc
        command: ["bash", "-c",
            "nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan auto 2>/dev/null | head -n 12"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.scanning = false
                var lines = this.text.split("\n")
                var seen = {}
                var out = []
                for (let i = 0; i < lines.length; i++) {
                    let line = (lines[i] || "").trim()
                    if (line === "") continue
                    let parts = line.split(":")
                    let inUse = parts[0] === "*"
                    let ssid = parts[1] || ""
                    let sig = parseInt(parts[2] || "0")
                    if (isNaN(sig)) sig = 0
                    let sec = parts.slice(3).join(":") || ""
                    if (ssid === "") ssid = "Hidden network"
                    let key = ssid + "|" + sig + "|" + sec
                    if (seen[key]) continue
                    seen[key] = true
                    out.push({ inUse: inUse, ssid: ssid, signal: sig, security: sec })
                }
                out.sort(function(a, b) {
                    if (a.inUse !== b.inUse) return a.inUse ? -1 : 1
                    return b.signal - a.signal
                })
                root.wifiNetworks = out
            }
        }
    }

    Process {
        id: actionProc
        command: ["bash", "-c", "true"]
        running: false
        onExited: root.refresh()
    }

    Process {
        id: wifiToggleProc
        command: ["bash", "-lc", "nmcli radio wifi on"]
        running: false
        onExited: root.refresh()
    }

    Process {
        id: speedProc
        command: ["bash", "-c",
            "dev=$(nmcli -t -f DEVICE,TYPE,STATE dev status 2>/dev/null | awk -F: '$3==\"connected\"{print $1; exit}'); " +
            "if [ -z \"$dev\" ]; then dev=$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i==\"dev\"){print $(i+1); exit}}'); fi; " +
            "if [ -n \"$dev\" ] && [ -r \"/sys/class/net/$dev/statistics/rx_bytes\" ]; then " +
            "  rx=$(cat /sys/class/net/$dev/statistics/rx_bytes 2>/dev/null); " +
            "  tx=$(cat /sys/class/net/$dev/statistics/tx_bytes 2>/dev/null); " +
            "  printf '%s\\t%s\\t%s\\n' \"$dev\" \"$rx\" \"$tx\"; " +
            "fi"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var txt = (this.text || "").trim()
                if (txt === "") {
                    root.rxSpeed = 0; root.txSpeed = 0
                    root.pushSpeedSample(0, 0)
                    return
                }
                var p = txt.split("\t")
                var dev = p[0] || ""
                var rx = parseFloat(p[1] || "-1")
                var tx = parseFloat(p[2] || "-1")
                if (dev !== "") root.device = dev
                if (isNaN(rx) || isNaN(tx)) return
                if (root.rxBytes >= 0 && root.txBytes >= 0) {
                    root.rxSpeed = Math.max(0, rx - root.rxBytes)
                    root.txSpeed = Math.max(0, tx - root.txBytes)
                    root.pushSpeedSample(root.rxSpeed, root.txSpeed)
                } else {
                    root.pushSpeedSample(0, 0)
                }
                root.rxBytes = rx
                root.txBytes = tx
            }
        }
    }

    Timer {
        interval: 1500
        running: root.visible && root.toolAvailable
        repeat: true
        onTriggered: speedProc.running = true
    }

    CloseHandler {
        target: root
    }

    GlassSurface {
        id: card
        anchors.fill: parent
        radius: 20
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        opacity: root.visible ? 1 : 0
        scale: root.visible ? 1 : 0.96
        animateColor: true

        Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }
        Behavior on scale { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent; onClicked: {} }

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 14
            clip: true
            contentWidth: width
            contentHeight: contentCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: contentCol
                width: flick.width
                spacing: 14

                Row {
                    width: parent.width
                    spacing: 8

                    Text {
                        text: "󰖩"
                        color: Theme.accent
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((16) * FontConfig.scale)}

                    Text {
                        width: parent.width - 70
                        text: I18n.t("Сеть", "Network")
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((15) * FontConfig.scale)
                        font.bold: true
                    }

                    Text {
                        text: root.scanning ? "󰑓" : "󰑐"
                        color: refreshArea.containsMouse ? Theme.accent : Theme.fgMuted
                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((14) * FontConfig.scale)
                        MouseArea {
                            id: refreshArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.refresh()
                        }
                    }
                }

                StatusMessage {
                    width: parent.width
                    visible: !root.toolAvailable
                    kind: "error"
                    icon: "󰖪"
                    title: I18n.t("nmcli не найден", "nmcli not found")
                    hint: I18n.t("Установите networkmanager, чтобы управлять сетью.", "Install NetworkManager to manage networks.")
                }

                Rectangle {
                    width: parent.width
                    visible: root.toolAvailable
                    radius: 14
                    color: Theme.chipFill
                    implicitHeight: statusCol.implicitHeight + 20

                    Column {
                        id: statusCol
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        Row {
                            width: parent.width
                            spacing: 10

                            Text {
                                text: {
                                    if (root.connType === "none") return "󰖪"
                                    if (root.connType === "ethernet") return "󰈀"
                                    return root.signalIcon(root.signal)
                                }
                                color: root.connType === "none" ? Theme.red : Theme.green
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((22) * FontConfig.scale)}

                            Column {
                                width: parent.width - 40
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: {
                                        if (root.connType === "none") return I18n.t("Нет подключения", "Offline")
                                        if (root.connType === "ethernet") return "Ethernet"
                                        return root.ssid !== "" ? root.ssid : "Wi-Fi"
                                    }
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((14) * FontConfig.scale)
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: {
                                        if (root.connType === "none") return I18n.t("Устройство не подключено", "Device disconnected")
                                        var parts = []
                                        if (root.device !== "") parts.push(root.device)
                                        if (root.ipAddr !== "") parts.push(root.ipAddr)
                                        if (root.connType === "wifi" && root.signal >= 0) parts.push(root.signal + "%")
                                        return parts.join("  ·  ")
                                    }
                                    color: Theme.fgMuted
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((11) * FontConfig.scale)
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        Rectangle { width: parent.width; height: 1; color: Theme.chipFillHover; visible: root.connType !== "none" }

                        Row {
                            width: parent.width
                            spacing: 10
                            visible: root.connType !== "none"

                            Column {
                                width: (parent.width - 10) / 2
                                spacing: 2
                                Text { text: I18n.t("󰁅 Загрузка", "󰁅 Download"); color: Theme.green; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                Text { text: root.formatSpeed(root.rxSpeed); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true }
                            }

                            Column {
                                width: (parent.width - 10) / 2
                                spacing: 2
                                Text { text: I18n.t("󰁝 Отдача", "󰁝 Upload"); color: Theme.orange; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                Text { text: root.formatSpeed(root.txSpeed); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true }
                            }
                        }

                        Item {
                            id: speedChart
                            width: parent.width
                            height: 74
                            visible: root.connType !== "none"

                            property var rxData: root.rxHistory || []
                            property var txData: root.txHistory || []
                            property real maxVal: {
                                var m = 1024
                                for (let i = 0; i < rxData.length; i++) m = Math.max(m, Number(rxData[i] || 0))
                                for (let j = 0; j < txData.length; j++) m = Math.max(m, Number(txData[j] || 0))
                                return m
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: 8
                                color: Theme.bg
                                border.color: Theme.chipFillHover
                                border.width: 1
                            }

                            Repeater {
                                model: 3
                                delegate: Rectangle {
                                    required property int index
                                    width: speedChart.width - 10
                                    height: 1
                                    x: 5
                                    y: 6 + index * ((speedChart.height - 12) / 3)
                                    color: Theme.chipFillHover
                                    opacity: 0.7
                                }
                            }

                            Canvas {
                                id: speedCanvas
                                anchors.fill: parent
                                anchors.margins: 5
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    function drawLine(data, color) {
                                        if (!data || data.length < 2) return
                                        var maxV = Math.max(1, speedChart.maxVal)
                                        ctx.strokeStyle = color
                                        ctx.lineWidth = 1.5
                                        ctx.lineJoin = "round"
                                        ctx.beginPath()
                                        for (let i = 0; i < data.length; i++) {
                                            let x = i * width / Math.max(1, data.length - 1)
                                            let v = Math.max(0, Number(data[i] || 0))
                                            let y = height - (v / maxV) * height
                                            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
                                        }
                                        ctx.stroke()
                                    }
                                    drawLine(speedChart.rxData, Theme.green)
                                    drawLine(speedChart.txData, Theme.orange)
                                }
                                Connections {
                                    target: root
                                    function onRxHistoryChanged() { speedCanvas.requestPaint() }
                                    function onTxHistoryChanged() { speedCanvas.requestPaint() }
                                }
                                Connections {
                                    target: Theme
                                    function onGreenChanged() { speedCanvas.requestPaint() }
                                    function onOrangeChanged() { speedCanvas.requestPaint() }
                                }
                                Component.onCompleted: requestPaint()
                            }

                            Row {
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                anchors.margins: 6
                                spacing: 8
                                Text { text: "↓"; color: Theme.green; font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale)}
                                Text { text: "↑"; color: Theme.orange; font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale)}
                            }
                        }
                    }
                }

                Row {
                    width: parent.width
                    visible: root.toolAvailable
                    spacing: 8

                    Text {
                        text: I18n.t("Wi-Fi сети", "Wi-Fi networks")
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((13) * FontConfig.scale)
                        font.bold: true
                    }

                    Text {
                        text: root.scanning ? I18n.t("(поиск...)", "(scanning…)") : ""
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((11) * FontConfig.scale)
                        visible: root.scanning
                    }
                }

                Column {
                    width: parent.width
                    visible: root.toolAvailable
                    spacing: 10

                    Item {
                        width: parent.width
                        height: tiles.tileRows * tiles.tileH + Math.max(0, tiles.tileRows - 1) * 10

                        GridLayout {
                            id: tiles
                            anchors.top: parent.top
                            width: parent.width
                            readonly property int tileW: 150
                            readonly property int tileH: 80
                            readonly property int gap: 10
                            readonly property int cols: Math.max(1, Math.min(rep.count, Math.floor((width + gap) / (tileW + gap))))
                            readonly property int tileRows: Math.ceil(rep.count / cols)
                            columns: cols
                            columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                            rowSpacing: gap

                            Repeater {
                                id: rep
                                model: root.wifiNetworks

                                delegate: Rectangle {
                                    id: networkTile
                                    required property var modelData
                                    width: 150
                                    height: 80
                                    radius: 14
                                    color: modelData.inUse ? Theme.emphasis(true, false, false) : (netMouse.containsMouse ? Theme.hoverButton() : Theme.chipFillHover)
                                    border.color: (modelData.inUse || netMouse.containsMouse) ? Theme.accent : Theme.chipFillHover
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                    Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                    Column {
                                        anchors.centerIn: parent
                                        width: 134
                                        spacing: 2

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: root.signalIcon(networkTile.modelData.signal)
                                            color: (networkTile.modelData.inUse || netMouse.containsMouse) ? Theme.accentInk : Theme.green
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((14) * FontConfig.scale)}

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 134
                                            horizontalAlignment: Text.AlignHCenter
                                            text: networkTile.modelData.ssid
                                            color: (networkTile.modelData.inUse || netMouse.containsMouse) ? Theme.accentInk : Theme.fg
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((11) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 134
                                            horizontalAlignment: Text.AlignHCenter
                                            text: networkTile.modelData.security && networkTile.modelData.security !== "--" ? networkTile.modelData.security : I18n.openNetwork
                                            color: (networkTile.modelData.inUse || netMouse.containsMouse) ? Theme.accentInk : Theme.fgMuted
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((10) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 134
                                            horizontalAlignment: Text.AlignHCenter
                                            text: networkTile.modelData.inUse ? I18n.t("Подключено", "Connected") : networkTile.modelData.signal + "%"
                                            color: (networkTile.modelData.inUse || netMouse.containsMouse) ? Theme.accentInk : Theme.fgMuted
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((10) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MouseArea {
                                        id: netMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (networkTile.modelData.inUse) {
                                                actionProc.command = ["bash", "-lc", "nmcli device disconnect " + (root.device || "wlan0")]
                                            } else {
                                                let ssid = (networkTile.modelData.ssid || "").replace(/'/g, "'\\''")
                                                actionProc.command = ["bash", "-lc", "nmcli dev wifi connect '" + ssid + "' || nm-connection-editor >/dev/null 2>&1 &"]
                                            }
                                            actionProc.running = true
                                        }
                                    }
                                }
                            }
                        }
                    }

                    StatusMessage {
                        width: parent.width
                        visible: root.wifiNetworks.length === 0
                        kind: root.scanning ? "info" : "empty"
                        icon: root.scanning ? "" : "󰖪"
                        title: root.scanning ? I18n.t("Поиск сетей…", "Scanning for networks…") : I18n.t("Сети не найдены", "No networks found")
                    }
                }

                Rectangle {
                    width: parent.width
                    visible: root.toolAvailable
                    height: 34
                    radius: 10
                    color: settingsMouse.containsMouse ? Theme.hoverButton() : Theme.chipFill
                    border.color: Theme.chipFillHover
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                    Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 8

                        Text {
                            text: root.wifiEnabled ? "󰖩" : "󰖪"
                            color: settingsMouse.containsMouse ? Theme.accentInk : Theme.fg
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((13) * FontConfig.scale)}

                        Text {
                            text: root.wifiEnabled ? I18n.t("Выключить Wi-Fi", "Disable Wi-Fi") : I18n.t("Включить Wi-Fi", "Enable Wi-Fi")
                            color: settingsMouse.containsMouse ? Theme.accentInk : Theme.fg
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((12) * FontConfig.scale)}
                    }

                    MouseArea {
                        id: settingsMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            wifiToggleProc.command = ["bash", "-lc", "nmcli radio wifi " + (root.wifiEnabled ? "off" : "on")]
                            wifiToggleProc.running = true
                        }
                    }
                }
            }
        }
    }
}
