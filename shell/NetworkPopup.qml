pragma ComponentBehavior: Bound
import QtQuick
import "menuparts" as PopupParts
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

BarPopupWindow {
    id: root
    interactionItem: card
    interactionRadius: card.effectiveRadius
    WlrLayershell.namespace: "quickshell-networkpopup"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur && !root.nativeBackdropRequested && root.revealProgress > 0 ? card : null; radius: card.radius }
    }

    property string connType: "none"
    property string profileName: ""
    property string cachedSsid: ""
    property int cachedSignal: -1
    readonly property string ssid: connType === "wifi" ? (currentAp?.ssid || cachedSsid) : ""
    readonly property int signal: connType === "wifi" ? (currentAp?.signal >= 0 ? currentAp.signal : cachedSignal) : -1
    property string device: ""
    property string ipAddr: ""
    property var wifiNetworks: []
    property bool scanning: false
    property bool wifiEnabled: true
    property bool radioKnown: false
    property bool wirelessPresent: false
    property bool statusKnown: false
    property bool trafficReady: false
    property string actionError: ""
    property var actionOutput: null
    readonly property string connectingTo: actionProc.running && actionProc.targetAp ? actionProc.targetAp.ssid : ""
    readonly property bool connected: connType === "ethernet" || connType === "wifi"
    readonly property var nearby: wifiNetworks.filter(n => !(n.inUse && connType === "wifi" &&
        (n.device ? n.device === device : n.ssid === ssid)))
    // A saved NetworkManager profile name is not necessarily the SSID.
    readonly property var currentAp: connType === "wifi" ? wifiNetworks.find(n => n.inUse &&
        (n.device ? n.device === device : n.ssid === cachedSsid || n.ssid === profileName)) : null
    function strength(n) {
        if (n < 0) return ""
        if (n >= 75) return I18n.t("Отличный сигнал", "Excellent signal")
        if (n >= 50) return I18n.t("Хороший сигнал", "Good signal")
        if (n >= 25) return I18n.t("Средний сигнал", "Fair signal")
        return I18n.t("Слабый сигнал", "Weak signal")
    }
    function securityLabel(text) {
        return !text || text === "--" ? I18n.openNetwork : text
    }
    function canConnect(n) {
        return !!n.ssid && !!n.device && !!n.bssid
    }
    function pendingNetwork(n) {
        return !!connectingTo && n.bssid === actionProc.targetAp.bssid && n.device === actionProc.targetAp.device
    }
    function disconnectDevice(dev) {
        if (!dev || actionProc.running || wifiToggleProc.running) return
        actionError = ""
        actionOutput = screen
        actionProc.targetAp = null
        actionProc.command = ["nmcli", "device", "disconnect", dev]
        actionProc.running = true
    }
    function selectNetwork(n) {
        if (actionProc.running || wifiToggleProc.running) return
        if (n.inUse) { disconnectDevice(n.device); return }
        if (!canConnect(n)) { Quickshell.execDetached(["nm-connection-editor"]); return }
        actionError = ""
        actionOutput = screen
        actionProc.targetAp = n
        // Positional (B)SSID targets this AP for activation. The similarly named
        // "bssid" option would permanently pin a newly created profile to one AP.
        actionProc.command = ["nmcli", "dev", "wifi", "connect", n.bssid, "ifname", n.device]
        actionProc.running = true
    }
    function toggleRadio() {
        if (!radioKnown || actionProc.running || wifiToggleProc.running) return
        actionError = ""
        actionOutput = screen
        wifiToggleProc.command = ["nmcli", "radio", "wifi", wifiEnabled ? "off" : "on"]
        wifiToggleProc.running = true
    }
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
        rxHistory = rxh
        txHistory = txh
    }

    IpcHandler {
        target: "networkpopup"
        function toggle(): void { root.togglePanel() }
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
            trafficReady = true
            pushSpeedSample(rxSpeed, txSpeed)
        } else {
            rxSpeed = 0
            txSpeed = 0
            trafficReady = false
            rxHistory = []; txHistory = []
        }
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
            root.rxHistory = []; root.txHistory = []; trafficReady = false
            actionError = ""; flick.contentY = 0
            if (root.toolAvailable) refresh()
        } else {
            refreshQueued = false
            sampledDevice = ""
            sampledAt = 0
        }
    }

    onToolAvailableChanged: if (visible && toolAvailable) refresh()
    onDeviceChanged: {
        sampledDevice = ""; sampledAt = 0; trafficReady = false
        rxHistory = []; txHistory = []
    }

    Process {
        id: statusProc
        onExited: Qt.callLater(root.flushRefresh)
        environment: ({ LC_ALL: "C" })
        command: ["bash", "-c",
            "nmcli -t -f TYPE,STATE,DEVICE,CONNECTION dev status 2>/dev/null; echo '---'; " +
            "nmcli -t -f IN-USE,SIGNAL,SSID,DEVICE dev wifi list --rescan no 2>/dev/null; echo '---'; " +
            "ip -4 -o addr show scope global 2>/dev/null; echo '---'; " +
            "nmcli -t -f WIFI g 2>/dev/null"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = this.text.split(/^---$/m)
                const rows = (parts[0] || "").trim().split("\n").map(root.fields)
                const active = rows.find(row => (row[0] === "wifi" || row[0] === "ethernet")
                    && (row[1] === "connected" || row[1] === "connected (externally)"))
                const aps = (parts[1] || "").trim().split("\n").map(root.fields)
                const ap = aps.find(row => row[0] === "*" && (!row[3] || row[3] === active?.[2]))
                const addresses = (parts[2] || "").trim().split("\n").map(line => line.trim().split(/\s+/))
                const wifiState = (parts[3] || "").trim().toLowerCase()
                root.radioKnown = ["on","off","enabled","disabled"].includes(wifiState)
                if (root.radioKnown) root.wifiEnabled = wifiState === "on" || wifiState === "enabled"
                root.statusKnown = root.radioKnown || rows.some(row => row.length >= 3)
                root.wirelessPresent = rows.some(row => row[0] === "wifi")
                root.connType = active?.[0] || "none"
                root.device = active?.[2] || ""
                root.profileName = active?.[3] ?? ""
                root.cachedSsid = root.connType === "wifi" ? (ap?.[2] ?? "") : ""
                root.cachedSignal = root.connType === "wifi" && /^\d{1,3}$/.test(ap?.[1] ?? "") ? Math.min(100, Number(ap[1])) : -1
                const ip = addresses.find(row => (row[1] || "").split("@")[0] === root.device && row[2] === "inet")
                root.ipAddr = ip?.[3] || ""
            }
        }
    }

    Process {
        id: scanProc
        onExited: Qt.callLater(root.flushRefresh)
        command: ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY,DEVICE,BSSID", "dev", "wifi", "list", "--rescan", "auto"]
        environment: ({ LC_ALL: "C" })
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.scanning = false
                // One row per network/security pair, not per access point. Prefer our
                // connected AP, otherwise the strongest sample. Rank before truncating.
                const best = new Map()
                for (const line of this.text.split("\n")) {
                    if (!line) continue
                    const f = root.fields(line)
                    if (f.length < 4) continue
                    const address = f[5] || ""
                    const n = { inUse: f[0] === "*", ssid: f[1], security: f[3] || "--", device: f[4] || "",
                        bssid: /^(?:[0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(address) ? address.toUpperCase() : "",
                        signal: /^\d{1,3}$/.test(f[2]) ? Math.min(100, Number(f[2])) : -1 }
                    const key = JSON.stringify([n.ssid, n.security])
                    const prev = best.get(key)
                    if (!prev || (n.inUse && !prev.inUse) || (n.inUse === prev.inUse && n.signal > prev.signal))
                        best.set(key, n)
                }
                root.wifiNetworks = Array.from(best.values()).sort((a,b) => Number(b.inUse)-Number(a.inUse)
                    || b.signal-a.signal || a.ssid.localeCompare(b.ssid) || a.security.localeCompare(b.security)).slice(0, 12)
            }
        }
    }

    Process {
        id: actionProc
        property var targetAp: null
        onExited: (code, status) => {
            if (code !== 0 || status !== 0) {
                root.actionError = targetAp ? I18n.t("Не удалось подключиться. Проверьте параметры сети.", "Could not connect. Check the network settings.")
                                              : I18n.t("Не удалось отключиться.", "Could not disconnect.")
                if (targetAp) Quickshell.execDetached(["nm-connection-editor"])
            }
            DesktopFeedback.report(code || status ? "error" : "success", code || status ? root.actionError :
                targetAp ? I18n.t("Сеть подключена", "Network connected") : I18n.t("Сеть отключена", "Network disconnected"), root.actionOutput)
            root.refresh()
        }
    }

    Process {
        id: wifiToggleProc
        onExited: (code, status) => {
            if (code !== 0 || status !== 0) root.actionError = I18n.t("Не удалось переключить Wi-Fi.", "Could not switch Wi-Fi.")
            DesktopFeedback.report(code || status ? "error" : "success", code || status ? root.actionError : I18n.t("Режим Wi-Fi изменён", "Wi-Fi switched"), root.actionOutput)
            root.refresh()
        }
    }

    Process {
        id: speedProc
        environment: ({ LC_ALL: "C" })
        // Read counters from the interface shown above. No second nmcli scan,
        // external ping or B/s estimate from an unrelated interface.
        command: ["sh", "-c", 'case "$1" in ""|*/*) exit 1;; esac; d="/sys/class/net/$1/statistics"; '
            + '[ -r "$d/rx_bytes" ] && [ -r "$d/tx_bytes" ] || exit 1; '
            + 'IFS= read -r rx < "$d/rx_bytes" && IFS= read -r tx < "$d/tx_bytes" '
            + '&& printf "%s\\t%s\\t%s\\n" "$1" "$rx" "$tx"', "fenestra-traffic", root.device]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.visible || root.closing) return
                var txt = (this.text || "").trim()
                if (txt === "") {
                    root.sampledDevice = ""
                    root.rxSpeed = 0; root.txSpeed = 0
                    root.sampledAt = 0; root.trafficReady = false
                    root.rxHistory = []; root.txHistory = []
                    return
                }
                var p = txt.split("\t")
                var dev = p[0] || ""
                var rx = parseFloat(p[1] || "-1")
                var tx = parseFloat(p[2] || "-1")
                if (!dev || dev !== root.device || !Number.isFinite(rx) || !Number.isFinite(tx) || rx < 0 || tx < 0) return
                root.sampleTraffic(dev, rx, tx, Date.now())
            }
        }
    }

    Timer {
        interval: 1500
        running: root.visible && !root.closing && root.toolAvailable && root.connected && root.device !== ""
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!speedProc.running) speedProc.running = true
    }

    CloseHandler {
        target: root
    }

    // All text, including SSIDs, is plain text. Network names never become
    // rich-text markup or shell syntax.
    component Caption: Text {
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
        color: Theme.glassPanelInk
        textFormat: Text.PlainText
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    component SignalBars: Row {
        id: meter
        required property int reading
        required property color ink
        property int barWidth: 4
        property int barHeight: 19
        spacing: Math.max(2, Math.round(barWidth * .5))
        height: barHeight
        Repeater {
            model: 4
            Rectangle {
                required property int index
                width: meter.barWidth
                height: Math.max(3, Math.round(meter.barHeight * (.28 + index * .24)))
                y: meter.barHeight - height
                radius: Math.max(1, width / 3)
                color: meter.ink
                opacity: meter.reading < 0 || meter.reading < index * 25 ? .22 : 1
            }
        }
        Accessible.ignored: true
    }
    component HeadAction: Rectangle {
        id: btn
        required property string glyph
        required property string name
        signal activated()
        implicitWidth: Math.round(34 * Theme.popupWidthScale)
        implicitHeight: implicitWidth
        radius: height / 2
        color: hit.containsMouse || hit.activeFocus ? Theme.chipFillHover : Theme.chipFill
        Caption {
            anchors.centerIn: parent
            text: btn.glyph
            font.pixelSize: Math.round(18 * FontConfig.scale)
        }
        PopupParts.BarPopupAction {
            id: hit
            label: btn.name
            onTriggered: btn.activated()
        }
    }

    BarPopupSurface {
        id: card
        host: root
        preferredWidth: 398
        preferredHeight: Math.min(contentStack.implicitHeight + 2 * Theme.popupInset, 565 * Theme.popupWidthScale)
        readingSurface: true

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: Theme.popupInset
            clip: true
            contentWidth: width
            contentHeight: contentStack.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: contentStack
                width: flick.width
                spacing: 11
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Caption {
                        Layout.fillWidth: true
                        text: I18n.t("Сеть", "Network")
                        font.pixelSize: Math.round(17 * FontConfig.scale)
                        font.bold: true
                    }
                    HeadAction {
                        visible: root.toolAvailable
                        glyph: "↻"
                        name: I18n.t("Обновить сети", "Refresh networks")
                        enabled: !root.scanning
                        onActivated: root.refresh()
                    }
                    HeadAction {
                        glyph: "×"
                        name: I18n.t("Закрыть", "Close")
                        onActivated: root.dismiss()
                    }
                }
                StatusMessage {
                    Layout.fillWidth: true
                    visible: !root.toolAvailable
                    kind: "error"; icon: "󰖪"
                    title: I18n.t("nmcli не найден", "nmcli not found")
                    hint: I18n.t("Установите NetworkManager, чтобы управлять сетью.", "Install NetworkManager to manage connections.")
                }
                Rectangle {
                    id: hero
                    objectName: "networkConnectionCard"
                    Layout.fillWidth: true
                    visible: root.toolAvailable
                    radius: Math.min(20, Theme.tileRadius + 4)
                    // An opaque tonal inset gives text a known contrast surface in
                    // Glass as well as both solid styles, regardless of wallpaper.
                    color: Qt.tint(Theme.bg, Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b,
                        root.connected ? .17 : .075))
                    readonly property color ink: Theme.readableInk(Theme.fg, color)
                    readonly property color dim: Theme.readableInk(Theme.fgMuted, color)
                    readonly property color mark: Theme.readableInk(Theme.accent, color)
                    implicitHeight: summary.implicitHeight + 26
                    ColumnLayout {
                        id: summary
                        x: 14; y: 13; width: hero.width - 28
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true; spacing: 6
                            Rectangle {
                                implicitWidth: 7; implicitHeight: 7; radius: 4
                                color: root.connected ? hero.mark : "transparent"
                                border.width: 1; border.color: root.connected ? hero.mark : hero.dim
                            }
                            Caption {
                                Layout.fillWidth: true; color: hero.dim
                                text: root.connected ? I18n.t("Подключено", "Connected") :
                                    root.connectingTo ? I18n.t("Подключение…", "Connecting…") : root.statusKnown ? I18n.t("Нет подключения", "Not connected") : I18n.t("Состояние сети", "Connection status")
                                font.pixelSize: Math.round(11 * FontConfig.scale)
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 12
                            Caption {
                                id: connectionName
                                objectName: "networkConnectionName"
                                Layout.fillWidth: true
                                color: hero.ink
                                text: root.connType === "ethernet" ? "Ethernet" : root.connType === "wifi" ?
                                      (root.ssid || (root.currentAp ? I18n.t("Скрытая сеть", "Hidden network") : "Wi-Fi")) : root.connectingTo ? root.connectingTo :
                                      !root.statusKnown && (root.scanning || statusProc.running) ?
                                      I18n.t("Проверка…", "Checking…") : !root.statusKnown ?
                                      I18n.t("Нет данных", "Status unavailable") : root.radioKnown && !root.wifiEnabled ?
                                      I18n.t("Wi-Fi выключен", "Wi-Fi is off") : I18n.t("Не в сети", "Offline")
                                font.pixelSize: Math.round(24 * FontConfig.scale)
                                font.weight: Font.DemiBold
                                maximumLineCount: 2; wrapMode: Text.Wrap
                            }
                            SignalBars {
                                visible: root.connType === "wifi" && root.signal >= 0
                                reading: root.signal; ink: hero.mark
                                barWidth: Math.round(6 * Theme.popupWidthScale)
                                barHeight: Math.round(31 * Theme.popupWidthScale)
                            }
                        }
                        Caption {
                            Layout.fillWidth: true; color: hero.dim
                            text: root.connType === "wifi" ?
                                ["Wi-Fi", root.strength(root.signal), root.currentAp ? root.securityLabel(root.currentAp.security) : ""].filter(Boolean).join("  ·  ")
                                : root.connType === "ethernet" ? I18n.t("Проводное соединение", "Wired connection")
                                : root.connectingTo ? I18n.t("Ожидаем ответа NetworkManager.", "Waiting for NetworkManager.")
                                : !root.statusKnown ? I18n.t("Проверьте службу NetworkManager.", "Check that NetworkManager is running.")
                                : root.radioKnown && !root.wifiEnabled ? I18n.t("Включите Wi-Fi для поиска сетей.", "Turn on Wi-Fi to find nearby networks.")
                                : root.wirelessPresent ? I18n.t("Выберите сеть поблизости.", "Choose a nearby network.")
                                : I18n.t("Подключите кабель или Wi-Fi адаптер.", "Connect a cable or Wi-Fi adapter.")
                            maximumLineCount: 2; wrapMode: Text.Wrap
                        }
                        Rectangle {
                            Layout.fillWidth: true; Layout.topMargin: 3
                            visible: root.connected
                            implicitHeight: 1; color: hero.dim; opacity: .20
                        }
                        RowLayout {
                            visible: root.connected
                            Layout.fillWidth: true; spacing: 14; Layout.topMargin: 1
                            ColumnLayout {
                                visible: root.ipAddr !== ""; Layout.fillWidth: true
                                spacing: 1
                                Caption { text: "IPv4"; font.pixelSize: Math.round(10 * FontConfig.scale); color: hero.dim }
                                Caption { Layout.fillWidth: true; text: root.ipAddr; color: hero.ink }
                            }
                            ColumnLayout {
                                visible: root.device !== ""; Layout.fillWidth: true
                                spacing: 1
                                Caption { text: I18n.t("Интерфейс", "Interface"); font.pixelSize: Math.round(10 * FontConfig.scale); color: hero.dim }
                                Caption { Layout.fillWidth: true; text: root.device; color: hero.ink }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            visible: root.connType === "wifi" && root.device !== ""
                            Item { Layout.fillWidth: true; implicitHeight: 1 }
                            Rectangle {
                                implicitWidth: leaveLabel.implicitWidth + 18
                                implicitHeight: Math.max(30, leaveLabel.implicitHeight + 8)
                                radius: height / 2
                                color: leaveHit.containsMouse || leaveHit.activeFocus ? Qt.tint(hero.color, Qt.rgba(hero.ink.r,hero.ink.g,hero.ink.b,.12)) : "transparent"
                                border.width: 1; border.color: Qt.rgba(hero.dim.r,hero.dim.g,hero.dim.b,.42)
                                Caption { id: leaveLabel; anchors.centerIn: parent; color: hero.ink; text: I18n.t("Отключиться", "Disconnect"); font.pixelSize: Math.round(11 * FontConfig.scale) }
                                PopupParts.BarPopupAction {
                                    id: leaveHit
                                    objectName: "networkDisconnect"
                                    enabled: !actionProc.running && !wifiToggleProc.running
                                    label: leaveLabel.text
                                    onTriggered: root.disconnectDevice(root.device)
                                }
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.toolAvailable && root.connected && root.trafficReady
                    spacing: 8
                    Repeater {
                        model: 2
                        Rectangle {
                            id: rate
                            required property int index
                            Layout.fillWidth: true; Layout.preferredWidth: 1
                            implicitHeight: reading.implicitHeight + 14
                            radius: Theme.tileRadius
                            color: Theme.glassEnabled ? Theme.bg : Theme.surface
                            RowLayout {
                                x: 8; width: parent.width - 16; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                                Column {
                                    id: reading; Layout.fillWidth: true; spacing: 1
                                    Caption {
                                        text: rate.index === 0 ? I18n.t("↓ Приём", "↓ Receive") : I18n.t("↑ Передача", "↑ Send")
                                        color: Theme.readableInk(Theme.fgMuted,rate.color); font.pixelSize: Math.round(10 * FontConfig.scale)
                                    }
                                    Caption {
                                        text: root.formatSpeed(rate.index === 0 ? root.rxSpeed : root.txSpeed)
                                        font.bold: true; color: Theme.readableInk(Theme.fg,rate.color)
                                    }
                                }
                                Canvas {
                                    id: spark
                                    Layout.preferredWidth: 37; Layout.preferredHeight: 20
                                    visible: dataPoints.length >= 2 && rate.width > 145 * Theme.popupWidthScale
                                    readonly property var dataPoints: rate.index === 0 ? root.rxHistory : root.txHistory
                                    readonly property color line: Theme.readableInk(rate.index === 0 ? Theme.accent : Theme.accent2,rate.color)
                                    onDataPointsChanged: if (visible) requestPaint()
                                    onVisibleChanged: if (visible) requestPaint()
                                    onLineChanged: if (visible) requestPaint()
                                    onPaint: {
                                        const ctx=getContext("2d"); ctx.clearRect(0,0,width,height)
                                        if (dataPoints.length < 2) return
                                        const peak=Math.max(1,...dataPoints)
                                        ctx.lineWidth=1.5; ctx.strokeStyle=line; ctx.lineJoin="round"; ctx.beginPath()
                                        for (let i=0;i<dataPoints.length;i++) {
                                            const x=1+(width-2)*i/(dataPoints.length-1), y=height-2-(height-4)*dataPoints[i]/peak
                                            if (i===0) ctx.moveTo(x,y); else ctx.lineTo(x,y)
                                        }
                                        ctx.stroke()
                                    }
                                }
                            }
                        }
                    }
                }
                RowLayout {
                    visible: root.toolAvailable && (root.wirelessPresent || root.wifiNetworks.length > 0)
                    Layout.fillWidth: true; spacing: 6
                    Caption { text: "Wi-Fi"; font.pixelSize: Math.round(15 * FontConfig.scale); font.weight: Font.DemiBold }
                    Caption {
                        Layout.fillWidth: true
                        color: Theme.glassPanelMutedInk; font.pixelSize: Math.round(11 * FontConfig.scale)
                        text: root.scanning ? I18n.t("Поиск…","Scanning…") : root.wifiEnabled && root.nearby.length ?
                              I18n.t("Сетей рядом: ", "Nearby: ") + root.nearby.length : ""
                    }
                    Rectangle {
                        id: radio
                        visible: root.radioKnown
                        implicitWidth: Math.round(45 * Theme.popupWidthScale)
                        implicitHeight: Math.round(27 * Theme.popupWidthScale)
                        radius: height / 2
                        color: root.wifiEnabled ? Theme.accent : Theme.surface1
                        border.color: root.wifiEnabled ? Theme.accent : Theme.fgMuted
                        border.width: 1
                        Rectangle {
                            width: parent.height - 8; height: width; radius: width / 2
                            y: 4; x: root.wifiEnabled ? parent.width - width - 4 : 4
                            color: Theme.readableInk(root.wifiEnabled ? Theme.bg : Theme.fg, radio.color)
                        }
                        PopupParts.BarPopupAction {
                            objectName: "networkRadio"
                            enabled: !actionProc.running && !wifiToggleProc.running
                            label: root.wifiEnabled ? I18n.t("Выключить Wi-Fi", "Turn Wi-Fi off") : I18n.t("Включить Wi-Fi", "Turn Wi-Fi on")
                            Accessible.role: Accessible.CheckBox
                            Accessible.checked: root.wifiEnabled
                            onTriggered: root.toggleRadio()
                        }
                    }
                }
                Rectangle {
                    id: list
                    Layout.fillWidth: true
                    visible: root.toolAvailable && root.wifiEnabled && root.nearby.length > 0
                    radius: Theme.tileRadius
                    color: Theme.glassEnabled ? Theme.bg : Theme.surface
                    implicitHeight: networks.implicitHeight
                    Column {
                        id: networks
                        width: parent.width
                        Repeater {
                            model: root.nearby
                            delegate: Rectangle {
                                id: row
                                required property int index
                                required property var modelData
                                width: networks.width
                                height: Math.max(Math.round(49 * Theme.popupWidthScale), rowInfo.implicitHeight + 10)
                                radius: list.radius
                                color: rowHit.containsMouse || rowHit.activeFocus ? Qt.tint(list.color,Qt.rgba(Theme.accent.r,Theme.accent.g,Theme.accent.b,.11)) : list.color
                                readonly property color ink: Theme.readableInk(Theme.fg, color)
                                readonly property color dim: Theme.readableInk(Theme.fgMuted, color)
                                RowLayout {
                                    x: 10; width: parent.width - 20; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                                    SignalBars { reading: row.modelData.signal; ink: row.dim; barWidth: 3; barHeight: 16 }
                                    ColumnLayout {
                                        id: rowInfo
                                        Layout.fillWidth: true; spacing: 1
                                        Caption { Layout.fillWidth: true; color: row.ink; font.weight: Font.DemiBold; text: row.modelData.ssid || I18n.t("Скрытая сеть", "Hidden network") }
                                        Caption {
                                            Layout.fillWidth: true; color: row.dim; font.pixelSize: Math.round(10 * FontConfig.scale)
                                            text: [root.securityLabel(row.modelData.security), !row.modelData.inUse && row.modelData.ssid && !root.canConnect(row.modelData)
                                                ? I18n.t("Неизвестная точка доступа", "Unknown access point") : root.strength(row.modelData.signal)].filter(Boolean).join("  ·  ")
                                        }
                                    }
                                    Caption {
                                        text: root.pendingNetwork(row.modelData) ? I18n.t("Подключение…", "Connecting…") :
                                              row.modelData.inUse ? I18n.t("Отключиться", "Disconnect") : root.canConnect(row.modelData) ? I18n.t("Подключить", "Connect") : I18n.t("Настроить", "Set up")
                                        color: Theme.readableInk(Theme.accent,row.color)
                                        font.pixelSize: Math.round(11 * FontConfig.scale)
                                    }
                                }
                                Rectangle { x: 10; width: parent.width - 20; height: 1; y: parent.height-1; visible: row.index < root.nearby.length - 1; color: row.dim; opacity: .16 }
                                PopupParts.BarPopupAction {
                                    id: rowHit
                                    objectName: "networkAccessPoint"
                                    enabled: !actionProc.running && !wifiToggleProc.running && (!row.modelData.inUse || !!row.modelData.device)
                                    label: (row.modelData.inUse ? I18n.t("Отключиться: ", "Disconnect: ") : root.canConnect(row.modelData)
                                           ? I18n.t("Подключить: ", "Connect: ") : I18n.t("Настроить: ", "Set up: "))
                                           + (row.modelData.ssid || I18n.t("Скрытая сеть", "Hidden network")) + " · " + root.securityLabel(row.modelData.security)
                                    onTriggered: root.selectNetwork(row.modelData)
                                }
                            }
                        }
                    }
                }
                Caption {
                    Layout.fillWidth: true
                    visible: root.toolAvailable && root.statusKnown && root.wifiEnabled && root.wirelessPresent && !root.nearby.length
                    text: root.scanning ? I18n.t("Поиск сетей…","Scanning for networks…") : I18n.t("Других сетей не найдено.", "No other networks found.")
                    color: Theme.glassPanelMutedInk
                    wrapMode: Text.Wrap
                }
                StatusMessage {
                    Layout.fillWidth: true; visible: root.actionError !== ""
                    kind: "error"; title: root.actionError
                }
            }
        }
    }
}
