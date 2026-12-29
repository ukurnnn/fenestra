pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "dock-config.js" as DockConfigJs

Scope {
    id: root

    property bool enabled: false
    property int iconSize: 36
    property bool magnification: true
    property int zoomPercent: 70
    property int zoomRadius: 3
    property int zoomSpeed: 100
    function setZoom(key, value) {
        if (key === "magnification") magnification = !!value
        else if (key === "zoomPercent") zoomPercent = Math.max(10, Math.min(100, Math.round(value)))
        else if (key === "zoomRadius") zoomRadius = Math.max(2, Math.min(5, Math.round(value)))
        else if (key === "zoomSpeed") zoomSpeed = Math.max(50, Math.min(200, Math.round(value)))
        else return
        save()
    }
    property string position: "bottom"
    readonly property PanelPlacement placement: PanelPlacement {
        defaultEdge: root.position
        defaultEnabled: root.enabled
        defaultSize: root.iconSize
        fallbackScreen: CompositorService.focusedScreen
        onEdited: root.save()
    }
    readonly property ProfileDockRules presentation: ProfileDockRules {}
    readonly property bool effectiveEnabled: placement.shown
    readonly property string effectivePosition: placement.edge
    readonly property int effectiveIconSize: placement.size
    function edgeOn(screen) {
        return MonitorLayouts.edge(screen, "dock")
    }
    property var pinnedApps: []
    property var resolvedPins: []
    property var availableApps: []
    // All docks share the compositor and application indexes. Only the list
    // of desktop IDs and their order belong to the individual output.
    readonly property var runningIds: {
        const ids = Object.create(null)
        for (const win of CompositorService.windows) {
            if (!win.app_id) continue
            const key = canonicalPin(win.app_id)
            if (!ids[key]) ids[key] = []
            ids[key].push(win)
        }
        return ids
    }
    readonly property var catalog: {
        const index = Object.create(null)
        for (const app of availableApps) {
            const key = canonicalPin(app.id)
            if (!index[key]) index[key] = app
        }
        return index
    }

    readonly property string repoDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, ""))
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

    function localPins(output) {
        return !!output && (MonitorLayouts.custom || MonitorLayouts.screens.length > 1)
    }
    function pinIdsOn(output) {
        return localPins(output) ? MonitorLayouts.settings(output, "dock").pinnedApps : root.pinnedApps
    }
    function resolvePins(ids) {
        if (ids === root.pinnedApps) return root.resolvedPins
        return ids.map(id => root.catalog[canonicalPin(id)]).filter(app => !!app)
    }
    function resolvedPinsOn(output) { return resolvePins(pinIdsOn(output)) }
    function isPinned(id, output) {
        var key = canonicalPin(id)
        if (key === "") return false
        var pins = pinIdsOn(output)
        for (let i = 0; i < pins.length; i++) {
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
            let obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false
            if (fromDefault !== true && obj.configVersion !== 1) return false
            root.placement.load(obj)
            root.enabled = obj.enabled === true
            root.iconSize = clampSize(obj.iconSize === undefined ? 36 : obj.iconSize)
            root.magnification = obj.magnification !== false
            root.zoomPercent = Number.isInteger(obj.zoomPercent) ? Math.max(10, Math.min(100, obj.zoomPercent)) : 70
            root.zoomRadius = Number.isInteger(obj.zoomRadius) ? Math.max(2, Math.min(5, obj.zoomRadius)) : 3
            root.zoomSpeed = Number.isInteger(obj.zoomSpeed) ? Math.max(50, Math.min(200, obj.zoomSpeed)) : 100
            root.position = DockConfigJs.normalizePosition(obj.position)
            let pins = []
            if (obj.pinnedApps instanceof Array) {
                for (let i = 0; i < obj.pinnedApps.length; i++) {
                    if (typeof obj.pinnedApps[i] !== "string") continue
                    let key = root.canonicalPin(obj.pinnedApps[i])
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
        atomicWrites: true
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

    function save() {
        cfgFile.setText(JSON.stringify({
            configVersion: root.configVersion,
            enabled: root.enabled,
            iconSize: root.iconSize,
            magnification: root.magnification,
            zoomPercent: root.zoomPercent,
            zoomRadius: root.zoomRadius,
            zoomSpeed: root.zoomSpeed,
            position: root.position,
            preferredOutput: root.placement.preferredOutput,
            outputProfiles: root.placement.outputProfiles,
            pinnedApps: root.pinnedApps
        }, null, 2) + "\n")
    }

    function refreshApps() {
        var entries = (DesktopEntries.applications && DesktopEntries.applications.values) || []
        var allEntries = []
        for (let i = 0; i < entries.length; i++) {
            let entry = entries[i]
            if (!entry || entry.noDisplay) continue
            allEntries.push(entry)
        }
        var pins = root.pinnedApps || []
        var used = {}
        var resolved = []
        for (let p = 0; p < pins.length; p++) {
            let id = root.canonicalPin(pins[p])
            if (id === "") continue
            for (let j = 0; j < allEntries.length; j++) {
                if (used[j]) continue
                if (root.canonicalPin(allEntries[j].id) !== id) continue
                resolved.push(allEntries[j])
                used[j] = true
                break
            }
        }
        var visible = []
        for (let q = 0; q < allEntries.length; q++) {
            if (used[q]) continue
            visible.push(allEntries[q])
        }
        visible.sort(function(a, b) {
            return String(a.name || "").localeCompare(String(b.name || ""))
        })
        var out = resolved.slice()
        for (let r = 0; r < visible.length; r++) out.push(visible[r])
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
        if (typeof v !== "boolean" || v === effectiveEnabled) return
        if (!placement.setLocal("enabled", v)) root.enabled = v
        save()
    }

    function setIconSize(v) {
        const n = clampSize(v)
        if (n === effectiveIconSize) return
        if (!placement.setLocal("iconSize", n)) root.iconSize = n
        save()
    }

    function setPosition(v) {
        if (!placement.validEdge(v) || v === effectivePosition) return
        if (!placement.setLocal("position", v)) root.position = v
        save()
    }

    function commitPins(output, pins, enable) {
        if (output && !MonitorLayouts.idFor(output)) return
        if (localPins(output)) {
            const changes = {pinnedApps:pins}
            if (enable) changes.enabled = true
            MonitorLayouts.patch(output, "dock", changes)
            return
        }
        if (enable && !placement.setLocal("enabled", true)) root.enabled = true
        root.pinnedApps = pins
        save()
    }

    function togglePin(id, output) {
        var key = root.canonicalPin(id)
        if (key === "") return
        var oldPins = pinIdsOn(output)
        var pins = []
        var found = false
        for (let i = 0; i < oldPins.length; i++) {
            let existing = root.canonicalPin(oldPins[i])
            if (existing === key) { found = true; continue }
            if (existing !== "" && pins.indexOf(existing) === -1) pins.push(existing)
        }
        if (!found) pins.push(key)
        commitPins(output, pins, !found)
    }

    function movePinnedApp(from, to, output) {
        var oldPins = pinIdsOn(output)
        var resolved = resolvePins(oldPins)
        var resolvedKeys = []
        for (let r = 0; r < resolved.length; r++)
            resolvedKeys.push(root.canonicalPin(resolved[r].id))
        var positions = []
        var ri = 0
        for (let i = 0; i < oldPins.length && ri < resolvedKeys.length; i++) {
            if (root.canonicalPin(oldPins[i]) === resolvedKeys[ri]) {
                positions.push(i)
                ri++
            }
        }
        if (from < 0 || from >= positions.length || to < 0 || to >= positions.length) return
        var pins = oldPins.slice()
        var moved = pins.splice(positions[from], 1)[0]
        pins.splice(positions[to], 0, moved)
        commitPins(output, pins, false)
    }
}
