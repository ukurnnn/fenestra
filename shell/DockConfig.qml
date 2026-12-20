pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "dock-config.js" as DockConfigJs

Item {
    id: root
    visible: false
    width: 0
    height: 0

    property bool enabled: false
    property int iconSize: 36
    property string position: "bottom"
    property var pinnedApps: []
    property var resolvedPins: []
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
        return DockConfigJs.clampIconSize(v)
    }

    function canonicalPin(id) {
        var key = String(id || "").trim().toLowerCase()
        if (key === "") return ""
        if (key.slice(-8) !== ".desktop") key = key + ".desktop"
        return key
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

    function loadDefaults() {
        if (defaultCfgFile.preload) defaultCfgFile.reload()
        else defaultCfgFile.preload = true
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
            root.position = DockConfigJs.normalizePosition(obj.position)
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
            var txt = cfgFile.text()
            if (!root.applyConfigText(txt, false)) {
                ConfigGuard.reportBroken("dock-config.json", txt)
                root.loadDefaults()
            }
        }

        onLoadFailed: function(error) {
            root.loadDefaults()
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
                position: root.position,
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

    function setPosition(v) {
        root.position = DockConfigJs.normalizePosition(v)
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

    function movePinnedApp(from, to) {
        var oldPins = root.pinnedApps || []
        var resolved = root.resolvedPins || []
        var resolvedKeys = []
        for (var r = 0; r < resolved.length; r++)
            resolvedKeys.push(root.canonicalPin(resolved[r].id))
        var positions = []
        var ri = 0
        for (var i = 0; i < oldPins.length && ri < resolvedKeys.length; i++) {
            if (root.canonicalPin(oldPins[i]) === resolvedKeys[ri]) {
                positions.push(i)
                ri++
            }
        }
        if (from < 0 || from >= positions.length || to < 0 || to >= positions.length) return
        var pins = oldPins.slice()
        var moved = pins.splice(positions[from], 1)[0]
        pins.splice(positions[to], 0, moved)
        root.pinnedApps = pins
        save()
    }
}
