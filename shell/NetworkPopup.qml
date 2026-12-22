pragma ComponentBehavior: Bound
import QtQuick
import "menuparts" as PopupParts
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

BarPopupWindow {
    id: root
    WlrLayershell.namespace: "quickshell-networkpopup"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? card : null; radius: card.radius }
    }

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
        function toggle(): void { root.togglePanel() }
    }

    function signalIcon(sig) {
        if (sig >= 75) return "󰤨"
        if (sig >= 50) return "󰤥"
        if (sig >= 25) return "󰤢"
        if (sig >= 0) return "󰤟"
        return "󰤯"
    }

    // nmcli -t escapes colons and backslashes in connection names and SSIDs.
    function fields(line) {
        const out = []
        let word = "", escaped = false
        for (const ch of line) {
            if (escaped) { word += ch; escaped = false }
            else if (ch === "\\") escaped = true
            else if (ch === ":") { out.push(word); word = "" }
            else word += ch
        }
        if (escaped) word += "\\"
        out.push(word)
        return out
    }

    property string sampledDevice: ""
    property double sampledAt: 0

    function sampleTraffic(dev, rx, tx, now) {
        const seconds = (now - sampledAt) / 1000
        if (sampledDevice === dev && sampledAt > 0 && seconds > 0 && rx >= rxBytes && tx >= txBytes) {
            rxSpeed = (rx - rxBytes) / seconds
            txSpeed = (tx - txBytes) / seconds
        } else {
            rxSpeed = 0
            txSpeed = 0
        }
        pushSpeedSample(rxSpeed, txSpeed)
        sampledAt = now
        sampledDevice = dev
        rxBytes = rx
        txBytes = tx
    }

    property bool refreshQueued: false
    function flushRefresh() {
        if (refreshQueued && !statusProc.running && !scanProc.running) refresh()
    }

    function refresh() {
        if (!root.visible || root.closing) return
        if (scanProc.running || statusProc.running) {
            refreshQueued = true
            return
        }
        refreshQueued = false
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
        } else {
            refreshQueued = false
            sampledDevice = ""
            sampledAt = 0
        }
    }

    Process {
        id: statusProc
        onExited: Qt.callLater(root.flushRefresh)
        environment: ({ LC_ALL: "C" })
        command: ["bash", "-c",
            "nmcli -t -f TYPE,STATE,DEVICE,CONNECTION dev status 2>/dev/null; echo '---'; " +
            "nmcli -t -f IN-USE,SIGNAL dev wifi list --rescan no 2>/dev/null; echo '---'; " +
            "ip -4 -o addr show scope global 2>/dev/null; echo '---'; " +
            "nmcli -t -f WIFI g 2>/dev/null"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = this.text.split(/^---$/m)
                const rows = (parts[0] || "").trim().split("\n").map(root.fields)
                const active = rows.find(row => (row[0] === "wifi" || row[0] === "ethernet")
                    && (row[1] === "connected" || row[1] === "connected (externally)"))
                const sig = /^\*:(\d{1,3})$/m.exec(parts[1] || "")
                const addresses = (parts[2] || "").trim().split("\n").map(line => line.trim().split(/\s+/))
                const wifiState = (parts[3] || "").trim().toLowerCase()
                if (wifiState) root.wifiEnabled = wifiState === "on" || wifiState === "enabled"
                root.connType = active?.[0] || "none"
                root.device = active?.[2] || ""
                root.ssid = root.connType === "wifi" ? active[3] || "" : ""
                root.signal = root.connType === "wifi" && sig ? Math.min(100, Number(sig[1])) : -1
                const ip = addresses.find(row => (row[1] || "").split("@")[0] === root.device && row[2] === "inet")
                root.ipAddr = ip?.[3] || ""
            }
        }
    }

    Process {
        id: scanProc
        onExited: Qt.callLater(root.flushRefresh)
        command: ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list", "--rescan", "auto"]
        environment: ({ LC_ALL: "C" })
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.scanning = false
                var lines = this.text.split("\n")
                const seen = new Set()
                var out = []
                for (let i = 0; i < lines.length && out.length < 12; i++) {
                    let line = lines[i]
                    if (line === "") continue
                    let parts = root.fields(line)
                    let inUse = parts[0] === "*"
                    let ssid = parts[1] || ""
                    let sig = parseInt(parts[2] || "0")
                    if (isNaN(sig)) sig = 0
                    let sec = parts.slice(3).join(":") || ""
                    const key = JSON.stringify([ssid, sig, sec, inUse])
                    if (seen.has(key)) continue
                    seen.add(key)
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
        property bool connecting: false
        onExited: (code, status) => {
            if (connecting && (code !== 0 || status !== 0)) Quickshell.execDetached(["nm-connection-editor"])
            root.refresh()
        }
    }

    Process {
        id: wifiToggleProc
        onExited: root.refresh()
    }

    Process {
        id: speedProc
        environment: ({ LC_ALL: "C" })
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
                if (!root.visible || root.closing) return
                var txt = (this.text || "").trim()
                if (txt === "") {
                    root.sampledDevice = ""
                    root.rxSpeed = 0; root.txSpeed = 0
                    root.pushSpeedSample(0, 0)
                    return
                }
                var p = txt.split("\t")
                var dev = p[0] || ""
                var rx = parseFloat(p[1] || "-1")
                var tx = parseFloat(p[2] || "-1")
                if (!dev || !Number.isFinite(rx) || !Number.isFinite(tx) || rx < 0 || tx < 0) return
                root.sampleTraffic(dev, rx, tx, Date.now())
            }
        }
    }

    Timer {
        interval: 1500
        running: root.visible && !root.closing && root.toolAvailable
        repeat: true
        onTriggered: speedProc.running = true
    }

    CloseHandler {
        target: root
    }

    BarPopupSurface {
        id: card
        host: root
        preferredWidth: 360
        preferredHeight: Math.min(contentCol.implicitHeight + 2 * Theme.popupInset, 460 * Theme.popupWidthScale)

        MouseArea { anchors.fill: parent; onClicked: {} }

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: Theme.popupInset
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
                        id: networkIcon
                        text: "󰖩"
                        color: Theme.accent
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((16) * FontConfig.scale)}

                    Text {
                        width: Math.max(0, parent.width - networkIcon.implicitWidth - refreshArea.parent.width - 2 * parent.spacing)
                        text: I18n.t("Сеть", "Network")
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((15) * FontConfig.scale)
                        font.bold: true
                    }

                    Item {
                        width: 32; height: 32
                        visible: root.toolAvailable
                        Text {
                            anchors.centerIn: parent
                            text: root.scanning ? "󰑓" : "󰑐"
                            color: refreshArea.containsMouse ? Theme.accent : Theme.fgMuted
                            font.family: FontConfig.family
                            font.pixelSize: Math.round(14 * FontConfig.scale)
                        }
                        PopupParts.BarPopupAction {
                            id: refreshArea
                            label: I18n.t("Обновить сети", "Refresh networks")
                            onTriggered: root.refresh()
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
                    radius: Theme.tileRadius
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
                                id: connectionIcon
                                text: {
                                    if (root.connType === "none") return "󰖪"
                                    if (root.connType === "ethernet") return "󰈀"
                                    return root.signalIcon(root.signal)
                                }
                                color: root.connType === "none" ? Theme.red : Theme.green
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((22) * FontConfig.scale)}

                            Column {
                                width: Math.max(0, parent.width - connectionIcon.implicitWidth - parent.spacing)
                                spacing: 2

                                Text {
                                    width: parent.width
                                    textFormat: Text.PlainText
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
                            readonly property int tileW: Math.max(1, Math.min(width, Math.round(150 * Theme.popupWidthScale)))
                            readonly property int tileH: Math.round(80 * Theme.popupWidthScale)
                            readonly property int gap: 10
                            readonly property int cols: Math.max(1, Math.min(rep.count, Math.floor((width + gap) / (tileW + gap))))
                            readonly property int tileRows: Math.ceil(rep.count / cols)
                            columns: cols
                            columnSpacing: gap
                            rowSpacing: gap

                            Repeater {
                                id: rep
                                model: root.wifiNetworks

                                delegate: Rectangle {
                                    id: networkTile
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: tiles.tileH
                                    radius: Theme.tileRadius
                                    color: Theme.tileFill(modelData.inUse, netMouse.containsMouse)
                                    border.color: (modelData.inUse || netMouse.containsMouse) ? Theme.accent : Theme.chipFillHover
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                    Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                    Column {
                                        anchors.centerIn: parent
                                        width: Math.max(1, parent.width - 16)
                                        spacing: 2

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: root.signalIcon(networkTile.modelData.signal)
                                            color: Theme.tileInk(networkTile.modelData.inUse, netMouse.containsMouse, true, networkTile.color)
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((14) * FontConfig.scale)}

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            textFormat: Text.PlainText
                                            text: networkTile.modelData.ssid || I18n.t("Скрытая сеть", "Hidden network")
                                            color: Theme.tileInk(networkTile.modelData.inUse, netMouse.containsMouse, false, networkTile.color)
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((11) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            text: networkTile.modelData.security && networkTile.modelData.security !== "--" ? networkTile.modelData.security : I18n.openNetwork
                                            color: Theme.tileInk(networkTile.modelData.inUse, netMouse.containsMouse, true, networkTile.color)
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((10) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            text: networkTile.modelData.inUse ? I18n.t("Подключено", "Connected") : networkTile.modelData.signal + "%"
                                            color: Theme.tileInk(networkTile.modelData.inUse, netMouse.containsMouse, true, networkTile.color)
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((10) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }
                                    }

                                    PopupParts.BarPopupAction {
                                        id: netMouse
                                        label: networkTile.modelData.ssid || I18n.t("Скрытая сеть", "Hidden network")
                                        enabled: !actionProc.running && !wifiToggleProc.running
                                        onTriggered: {
                                            const network = networkTile.modelData
                                            if (!network.inUse && !network.ssid) {
                                                Quickshell.execDetached(["nm-connection-editor"])
                                                return
                                            }
                                            if (network.inUse && !root.device) return
                                            actionProc.connecting = !network.inUse
                                            actionProc.command = network.inUse ? ["nmcli", "device", "disconnect", root.device]
                                                                                : ["nmcli", "dev", "wifi", "connect", network.ssid]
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
                    height: Math.round(36 * Theme.popupWidthScale)
                    radius: Theme.tileRadius
                    color: Theme.tileFill(false, settingsMouse.containsMouse)
                    border.color: Theme.chipFillHover
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                    Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 8

                        Text {
                            text: root.wifiEnabled ? "󰖩" : "󰖪"
                            color: Theme.tileInk(false, settingsMouse.containsMouse, false, settingsMouse.parent.color)
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((13) * FontConfig.scale)}

                        Text {
                            text: root.wifiEnabled ? I18n.t("Выключить Wi-Fi", "Disable Wi-Fi") : I18n.t("Включить Wi-Fi", "Enable Wi-Fi")
                            color: Theme.tileInk(false, settingsMouse.containsMouse, false, settingsMouse.parent.color)
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((12) * FontConfig.scale)}
                    }

                    PopupParts.BarPopupAction {
                        label: root.wifiEnabled ? I18n.t("Выключить Wi-Fi", "Disable Wi-Fi") : I18n.t("Включить Wi-Fi", "Enable Wi-Fi")
                        id: settingsMouse
                        enabled: !wifiToggleProc.running && !actionProc.running
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onTriggered: {
                            wifiToggleProc.command = ["nmcli", "radio", "wifi", root.wifiEnabled ? "off" : "on"]
                            wifiToggleProc.running = true
                        }
                    }
                }
            }
        }
    }
}
