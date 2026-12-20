pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false; width: 0; height: 0

    property bool available: false
    property bool powered: false
    property bool busy: false
    property bool scanning: false
    property var devices: [] // {mac,name,connected,paired,icon,battery,iconGlyph}
    property string statusMessage: ""
    readonly property bool toolAvailable: Dependencies.available("bluetooth")

    function validMac(mac) {
        return /^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$/.test((mac || "") + "")
    }
    function refreshStatus() {
        if (!available) {
            statusMessage = I18n.t("Bluetooth недоступен (bluetoothctl/bluez не найден)", "Bluetooth unavailable (bluetoothctl/bluez missing)")
            return
        }
        if (!powered) {
            statusMessage = I18n.t("Bluetooth выключен", "Bluetooth off")
            return
        }
        if (scanning) {
            statusMessage = I18n.t("Идёт поиск устройств…", "Scanning for devices…")
            return
        }
        var n = devices ? devices.length : 0
        statusMessage = I18n.t("Bluetooth включён", "Bluetooth on") + (n > 0 ? I18n.t(" · устройств: ", " · devices: ") + n : "")
    }
    function refresh() {
        if (!toolAvailable) {
            available = false; powered = false; devices = []; scanning = false
            refreshStatus()
            return
        }
        if (!detectProc.running) detectProc.running = true
    }
    function refreshDevices() { if (available && powered && !listProc.running) listProc.running = true }

    function togglePower() {
        if (!available || busy) return
        busy = true
        if (powered && scanning) {
            scanning = false
            if (scanProc.running) scanProc.running = false
        }
        setProc.command = ["bluetoothctl", "power", powered ? "off" : "on"]
        setProc.running = true
    }
    function startScan() {
        if (!available || !powered || busy || scanning || scanProc.running) return
        scanning = true
        refreshStatus()
        scanProc.running = true
    }
    function stopScan() {
        if (!scanning) return
        scanning = false
        refreshStatus()
        if (scanProc.running) scanProc.running = false
        if (available && powered) scanOffProc.running = true
    }
    function toggleScan() {
        if (scanning) stopScan()
        else startScan()
    }
    function connect(mac) {
        if (!available || busy || !validMac(mac)) return
        busy = true
        var paired = false
        for (var i = 0; i < devices.length; i++) {
            if (devices[i].mac === mac) { paired = devices[i].paired; break }
        }
        if (paired) {
            setProc.command = ["bluetoothctl", "connect", mac]
        } else {
            setProc.command = ["bash", "-lc",
                "bluetoothctl pair '" + mac + "' >/dev/null 2>&1 && bluetoothctl connect '" + mac + "'"]
        }
        setProc.running = true
    }
    function disconnect(mac) {
        if (!available || busy || !validMac(mac)) return
        busy = true
        setProc.command = ["bluetoothctl", "disconnect", mac]
        setProc.running = true
    }

    function iconFor(d) {
        var n = ((d.name || "") + " " + (d.icon || "")).toLowerCase()
        if (n.indexOf("head") !== -1 || n.indexOf("audio") !== -1) return "󰋋"
        if (n.indexOf("phone") !== -1) return "󰄜"
        if (n.indexOf("keyboard") !== -1) return "󰌌"
        if (n.indexOf("mouse") !== -1) return "󰍽"
        return "󰂯"
    }

    Process {
        id: detectProc
        command: ["bash", "-lc", "command -v bluetoothctl >/dev/null 2>&1 || { echo unavailable; exit 0; }; bluetoothctl show 2>/dev/null | awk -F': ' '/Powered:/{p=$2} END{if(p==\"\") print \"unavailable\"; else print \"ok\\t\" p}'"]
        running: root.toolAvailable
        stdout: StdioCollector {
            onStreamFinished: {
                var txt = (this.text || "").trim()
                if (txt === "" || txt === "unavailable") {
                    root.available = false; root.powered = false; root.devices = []; root.scanning = false
                    root.refreshStatus()
                    return
                }
                var p = txt.split("\t")
                root.available = p[0] === "ok"
                root.powered = (p[1] || "").trim() === "yes"
                if (!root.available || !root.powered) {
                    root.scanning = false
                    root.devices = []
                } else {
                    root.refreshDevices()
                }
                root.refreshStatus()
            }
        }
    }

    Process {
        id: listProc
        command: ["bash", "-lc",
            "bluetoothctl devices 2>/dev/null | while read -r _ mac rest; do " +
            "  [ -n \"$mac\" ] || continue; " +
            "  info=$(bluetoothctl info \"$mac\" 2>/dev/null); " +
            "  name=$(printf '%s\\n' \"$info\" | awk -F': ' '/Name:/{print $2; exit}'); " +
            "  [ -n \"$name\" ] || name=\"$rest\"; " +
            "  icon=$(printf '%s\\n' \"$info\" | awk -F': ' '/Icon:/{print $2; exit}'); " +
            "  conn=$(printf '%s\\n' \"$info\" | awk -F': ' '/Connected:/{print $2; exit}'); " +
            "  pair=$(printf '%s\\n' \"$info\" | awk -F': ' '/Paired:/{print $2; exit}'); " +
            "  bat=$(printf '%s\\n' \"$info\" | awk -F'[()]' '/Battery Percentage:/{gsub(/[^0-9]/,\"\",$2); print $2; exit}'); " +
            "  printf '%s\\t%s\\t%s\\t%s\\t%s\\t%s\\n' \"$mac\" \"$name\" \"$conn\" \"$pair\" \"$icon\" \"$bat\"; " +
            "done"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = (this.text || "").trim().split("\n")
                var out = []
                for (var i = 0; i < lines.length; i++) {
                    var line = (lines[i] || "").trim()
                    if (line === "") continue
                    var p = line.split("\t")
                    var d = {
                        mac: p[0] || "", name: p[1] || p[0] || "", connected: (p[2] || "") === "yes",
                        paired: (p[3] || "") === "yes", icon: p[4] || "", battery: parseInt(p[5] || "") || -1
                    }
                    d.iconGlyph = root.iconFor(d)
                    out.push(d)
                }
                out.sort(function(a,b) { return (b.connected?1:0)-(a.connected?1:0) || (b.paired?1:0)-(a.paired?1:0) })
                root.devices = out
                root.refreshStatus()
            }
        }
    }

    Process {
        id: scanProc
        command: ["bluetoothctl", "--timeout", "10", "scan", "on"]
        running: false
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: {
            if (root.scanning) {
                root.scanning = false
                root.refreshStatus()
                if (root.available && root.powered) root.refreshDevices()
            }
        }
    }

    Process {
        id: scanOffProc
        command: ["bluetoothctl", "scan", "off"]
        running: false
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: { if (root.available && root.powered) root.refreshDevices() }
    }

    Process {
        id: setProc
        command: ["true"]; running: false
        onExited: { root.busy = false; root.refresh() }
    }

    Component.onCompleted: refresh()
}
