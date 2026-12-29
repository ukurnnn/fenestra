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
    property string controllerState: "checking"
    readonly property string statusMessage: {
        if (root.controllerState === "missing-tool")
            return I18n.t("Нет bluetoothctl в PATH этой сессии (Arch: bluez-utils).", "bluetoothctl is not on this session’s PATH (Arch: bluez-utils).")
        switch (root.controllerState) {
        case "checking": return I18n.t("Проверка Bluetooth…", "Checking Bluetooth…")
        case "missing-service": return I18n.t("Установлен bluetoothctl, но нет службы BlueZ (Arch: bluez).", "bluetoothctl is installed, but the BlueZ service is missing (Arch: bluez).")
        case "service-offline": return I18n.t("BlueZ не запущен. Проверьте: systemctl status bluetooth.service", "BlueZ is not running. Check: systemctl status bluetooth.service")
        case "bus-unavailable": return I18n.t("Системная шина D-Bus недоступна для проверки BlueZ.", "Cannot reach BlueZ through the system D-Bus.")
        case "no-controller": return I18n.t("BlueZ запущен, но адаптер не найден. Проверьте подключение и rfkill.", "BlueZ is running but no adapter was found. Check the adapter and rfkill.")
        case "off": return I18n.t("Bluetooth выключен", "Bluetooth off")
        case "on":
            if (root.scanning) return I18n.t("Идёт поиск устройств…", "Scanning for devices…")
            return I18n.t("Bluetooth включён", "Bluetooth on") + (root.devices.length ? I18n.t(" · устройств: ", " · devices: ") + root.devices.length : "")
        default: return I18n.t("Не удалось прочитать состояние адаптера Bluetooth.", "Could not read the Bluetooth controller state.")
        }
    }

    function validMac(mac) {
        return /^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$/.test((mac || "") + "")
    }

    function applyStatus(state, list) {
        controllerState = state
        available = state === "on" || state === "off"
        powered = state === "on"
        if (!powered) scanning = false
        devices = powered && Array.isArray(list) ? list.map(d => Object.assign({}, d, { iconGlyph: iconFor(d) })) : []
    }

    function refresh() { if (!detectProc.running) detectProc.running = true }
    function refreshDevices() { if (available && powered) refresh() }

    function togglePower(output) {
        if (!available || busy) return
        setProc.output = output ?? null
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
        scanProc.running = true
    }
    function stopScan() {
        if (!scanning) return
        scanning = false
        if (scanProc.running) scanProc.running = false
        if (available && powered) scanOffProc.running = true
    }
    function toggleScan() {
        if (scanning) stopScan()
        else startScan()
    }
    function connect(mac, output) {
        if (!available || busy || !validMac(mac)) return
        setProc.output = output ?? null
        busy = true
        var paired = false
        for (let i = 0; i < devices.length; i++) {
            if (devices[i].mac === mac) { paired = devices[i].paired; break }
        }
        if (paired) {
            setProc.command = ["bluetoothctl", "connect", mac]
        } else {
            setProc.command = ["bash", "-c",
                "bluetoothctl pair '" + mac + "' >/dev/null 2>&1 && bluetoothctl connect '" + mac + "'"]
        }
        setProc.running = true
    }
    function disconnect(mac, output) {
        if (!available || busy || !validMac(mac)) return
        setProc.output = output ?? null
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
        command: ["python3", "-B", decodeURIComponent(String(Qt.resolvedUrl("tools/bluetooth_status.py")).replace(/^file:\/\//, "")), "--json"]
        running: false
        stdout: StdioCollector { id: controllerResult }
        onExited: (code, status) => {
            if (code === 0 && status === 0) {
                try {
                    const snapshot = JSON.parse(controllerResult.text)
                    root.applyStatus(snapshot.state, snapshot.devices)
                    return
                } catch (_) {}
            }
            root.applyStatus("unavailable", [])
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
        property var output: null
        command: ["true"]; running: false
        onExited: (code, status) => {
            root.busy = false
            if (code || status) DesktopFeedback.report("error", I18n.t("Ошибка Bluetooth", "Bluetooth action failed"), setProc.output)
            else DesktopFeedback.report("success", I18n.t("Настройки Bluetooth обновлены", "Bluetooth settings updated"), setProc.output)
            root.refresh()
        }
    }
    Timer {
        running: root.busy
        interval: 650
        onTriggered: DesktopFeedback.report("progress", I18n.t("Ожидание Bluetooth…", "Waiting for Bluetooth…"), setProc.output)
    }

    Component.onCompleted: refresh()
}
