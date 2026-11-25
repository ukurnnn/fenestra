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
    property var resolvedPins: []
    property var availableApps: []
    property var hiddenAppTokens: [
        "avahi", "bssh", "bvnc", "qv4l2", "qvidcap", "kdeconnect", "xterm", "uxterm", "htop",
        "java", "openjdk", "jconsole", "jshell", "qdbusviewer", "linguist", "designer", "assistant",
        "pinentry-qt", "about", "settings", "bulk-rename", "cmake", "crosshair", "grub-customizer",
        "lstopo", "yad-", "legacy-launcher", "proxy", "handler", "zeroconf", "locality"
    ]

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

    function canonicalPin(id) {
        var key = String(id || "").trim().toLowerCase()
        if (key === "") return ""
        if (key.slice(-8) !== ".desktop") key = key + ".desktop"
        return key
    }

    function isHiddenApp(entry) {
        if (!entry) return false
        var id = String(entry.id || "").toLowerCase()
        var name = String(entry.name || "").toLowerCase()
        var tokens = root.hiddenAppTokens || []
        for (var i = 0; i < tokens.length; i++) {
            var token = String(tokens[i]).toLowerCase()
            if (id.indexOf(token) !== -1 || name.indexOf(token) !== -1) return true
        }
        return false
    }

    function isPinned(id) {
        var key = canonicalPin(id)
        if (key === "") return false
        var pins = root.pinnedApps || []
        for (var i = 0; i < pins.length; i++) {
            if (canonicalPin(pins[i]) === key) return true
        }
        return false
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
                    if (typeof obj.pinnedApps[i] !== "string") continue
                    var key = root.canonicalPin(obj.pinnedApps[i])
                    if (key !== "" && pins.indexOf(key) === -1) pins.push(key)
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
        var allEntries = []
        for (var i = 0; i < entries.length; i++) {
            var entry = entries[i]
            if (!entry || entry.noDisplay) continue
            allEntries.push(entry)
        }
        var pins = root.pinnedApps || []
        var used = {}
        var resolved = []
        for (var p = 0; p < pins.length; p++) {
            var id = root.canonicalPin(pins[p])
            if (id === "") continue
            for (var j = 0; j < allEntries.length; j++) {
                if (used[j]) continue
                if (root.canonicalPin(allEntries[j].id) !== id) continue
                resolved.push(allEntries[j])
                used[j] = true
                break
            }
        }
        var visible = []
        for (var q = 0; q < allEntries.length; q++) {
            if (used[q]) continue
            if (root.isHiddenApp(allEntries[q])) continue
            visible.push(allEntries[q])
        }
        visible.sort(function(a, b) {
            return String(a.name || "").localeCompare(String(b.name || ""))
        })
        var out = resolved.slice()
        for (var r = 0; r < visible.length; r++) out.push(visible[r])
        root.resolvedPins = resolved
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
        var key = root.canonicalPin(id)
        if (key === "") return
        var oldPins = root.pinnedApps || []
        var pins = []
        var found = false
        for (var i = 0; i < oldPins.length; i++) {
            var existing = root.canonicalPin(oldPins[i])
            if (existing === key) { found = true; continue }
            if (existing !== "" && pins.indexOf(existing) === -1) pins.push(existing)
        }
        if (!found) pins.push(key)
        root.pinnedApps = pins
        save()
    }
}
