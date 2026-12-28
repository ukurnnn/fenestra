pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Only decode keyboard layout events. Never synthesize keystrokes.
Scope {
    id: seat
    required property string backend
    property var layouts: []
    property int index: -1
    property string hyprName: ""
    property string hyprTarget: ""
    readonly property bool niri: backend === "niri"
    readonly property bool hypr: backend === "hyprland"
    readonly property string name: niri ? String(layouts[index] || "") : hyprName
    readonly property string label: !name ? "—" : /^English/i.test(name) ? "EN"
        : /^Russian/i.test(name) ? "RU" : name.slice(0, 3).toUpperCase()
    readonly property bool canSwitch: name !== "" && (niri ? layouts.length > 1 : hyprTarget !== "")
    function next() {
        if (!canSwitch || change.running) return
        change.command = niri ? ["niri", "msg", "action", "switch-layout", "next"]
                              : ["hyprctl", "switchxkblayout", hyprTarget, "next"]
        change.running = true
    }
    function refresh() {
        if ((niri || hypr) && !events.connected) { events.connected = true; return }
        if (hypr) {
            if (devices.running) devices.again = true
            else devices.running = true
        }
    }
    function updateDevices(data) {
        const keys = (data.keyboards || []).filter(k => {
            const map = k?.active_keymap || k?.activeKeymap
            return typeof map === "string" && !/^(error|\[error\]|none|)$/i.test(map.trim())
        })
        const keyboard = keys.find(k => k.main) || keys[0]
        hyprName = (keyboard?.active_keymap || keyboard?.activeKeymap || "").trim()
        if (typeof keyboard?.layout === "string" && !keyboard.layout.includes(",")) {
            hyprTarget = ""
            return
        }
        const target = keyboard?.name || ""
        hyprTarget = /^[a-zA-Z0-9_.-]+$/.test(target) && !["all", "main", "active", "current"].includes(target)
            ? target : keyboard?.main ? "current" : ""
    }
    Process {
        id: change
        onExited: if (seat.hypr) seat.refresh()
    }
    Process {
        id: devices
        property bool again: false
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { seat.updateDevices(JSON.parse(this.text)) }
                catch (_) { seat.updateDevices({}) }
            }
        }
        onExited: if (again) { again = false; Qt.callLater(seat.refresh) }
    }
    Socket {
        id: events
        path: seat.niri ? Quickshell.env("NIRI_SOCKET") : seat.hypr
            ? Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/.socket2.sock" : ""
        connected: path !== ""
        onConnectionStateChanged: {
            if (!connected) { seat.layouts = []; seat.updateDevices({}); return }
            if (seat.niri) { write('"EventStream"\n'); flush() }
            else seat.refresh()
        }
        parser: SplitParser {
            onRead: line => {
                if (seat.hypr) {
                    if (/^(activelayout|configreloaded|deviceadded|deviceremoved)>>/.test(line)) seat.refresh()
                    return
                }
                if (!line.startsWith('{"KeyboardLayout')) return
                try {
                    const e = JSON.parse(line)
                    const maps = e.KeyboardLayoutsChanged?.keyboard_layouts
                    if (Array.isArray(maps?.names)) seat.layouts = maps.names
                    const idx = maps?.current_idx ?? e.KeyboardLayoutSwitched?.idx
                    if (Number.isInteger(idx)) seat.index = idx
                } catch (_) {}
            }
        }
    }
}
