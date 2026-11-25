pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    width: 0
    height: 0

    property bool enabled: false
    property int iconSize: 36
    property var pinnedApps: []
    property var availableApps: []

    readonly property string repoDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")
    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string configDir: configHome + "/quickshell"
    readonly property string configPath: configDir + "/dock-config.json"
    readonly property string defaultConfigPath: repoDir + "/dock-config.default.json"
    readonly property int configVersion: 1

    function clampSize(v) {
        var n = parseInt(v)
        if (isNaN(n)) return 36
        return Math.max(24, Math.min(56, n))
    }

    function applyConfigText(txt, fromDefault) {
        var text = (txt || "").trim()
        if (text === "") return false
        try {
            var obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false
            if (fromDefault !== true && obj.configVersion !== 1) return false
            root.enabled = obj.enabled === true
            root.iconSize = clampSize(obj.iconSize === undefined ? 36 : obj.iconSize)
            var pins = []
            if (obj.pinnedApps instanceof Array) {
                for (var i = 0; i < obj.pinnedApps.length; i++) {
                    var id = obj.pinnedApps[i]
                    if (typeof id === "string" && id !== "" && pins.indexOf(id) === -1) pins.push(id)
                }
            }
            root.pinnedApps = pins
            root.refreshApps()
            return true
        } catch (e) {
            return false
        }
    }

    FileView {
        id: cfgFile
        path: root.configPath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            if (!root.applyConfigText(cfgFile.text(), false))
                defaultCfgFile.reload()
        }

        onLoadFailed: function(error) {
            defaultCfgFile.reload()
        }

        onFileChanged: cfgFile.reload()
    }

    FileView {
        id: defaultCfgFile
        path: root.defaultConfigPath
        preload: false
        printErrors: false
        onLoaded: { root.applyConfigText(defaultCfgFile.text(), true) }
    }

    Process {
        id: saveProc
        command: ["bash", "-c", "true"]
        running: false
    }

    function save() {
        try {
            var obj = {
                configVersion: root.configVersion,
                enabled: root.enabled === true,
                iconSize: root.iconSize,
                pinnedApps: (root.pinnedApps || []).slice()
            }
            var json = JSON.stringify(obj).replace(/'/g, "'\\''")
            var dir = root.configDir.replace(/'/g, "'\\''")
            var path = root.configPath.replace(/'/g, "'\\''")
            saveProc.command = ["bash", "-lc", "mkdir -p '" + dir + "' && printf '%s' '" + json + "' > '" + path + "'"]
            saveProc.running = true
        } catch (e) {
        }
    }

    function refreshApps() {
        var entries = (DesktopEntries.applications && DesktopEntries.applications.values) || []
        var visible = []
        for (var i = 0; i < entries.length; i++) {
            var entry = entries[i]
            if (!entry || entry.noDisplay) continue
            visible.push(entry)
        }
        var pins = root.pinnedApps || []
        var used = {}
        var out = []
        for (var p = 0; p < pins.length; p++) {
            var id = String(pins[p]).toLowerCase()
            for (var j = 0; j < visible.length; j++) {
                if (used[j]) continue
                if (String(visible[j].id || "").toLowerCase() !== id) continue
                out.push(visible[j])
                used[j] = true
                break
            }
        }
        var rest = []
        for (var k = 0; k < visible.length; k++) if (!used[k]) rest.push(visible[k])
        rest.sort(function(a, b) {
            return String(a.name || "").localeCompare(String(b.name || ""))
        })
        for (var r = 0; r < rest.length; r++) out.push(rest[r])
        root.availableApps = out
    }

    onPinnedAppsChanged: root.refreshApps()

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() { root.refreshApps() }
    }

    Component.onCompleted: root.refreshApps()

    function setEnabled(v) {
        root.enabled = v === true
        save()
    }

    function setIconSize(v) {
        root.iconSize = clampSize(v)
        save()
    }

    function togglePin(id) {
        var key = String(id || "")
        if (key === "") return
        var pins = (root.pinnedApps || []).slice()
        var idx = pins.indexOf(key)
        if (idx >= 0) pins.splice(idx, 1)
        else pins.push(key)
        root.pinnedApps = pins
        save()
    }
}
