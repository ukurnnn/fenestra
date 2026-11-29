pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    width: 0
    height: 0

    property bool widgetsEnabled: true
    property string variant: "combo"
    property string orientation: "row"
    property string position: "top-right"
    property bool showSeconds: true

    readonly property var variants: ["combo", "clocks", "stats"]
    readonly property var orientations: ["row", "column"]
    readonly property var positions: ["top-left", "top-right", "bottom-left", "bottom-right"]

    readonly property string repoDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")
    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string configDir: configHome + "/quickshell"
    readonly property string configPath: configDir + "/widget-config.json"
    readonly property string defaultConfigPath: repoDir + "/widget-config.default.json"
    readonly property int configVersion: 1

    function setEnabled(v) { root.widgetsEnabled = v === true; save() }
    function setVariant(v) {
        if (root.variants.indexOf(v) !== -1) { root.variant = v; save() }
    }
    function setOrientation(v) {
        if (root.orientations.indexOf(v) !== -1) { root.orientation = v; save() }
    }
    function setPosition(v) {
        if (root.positions.indexOf(v) !== -1) { root.position = v; save() }
    }
    function setShowSeconds(v) { root.showSeconds = v === true; save() }

    function applyConfigText(txt, fromDefault) {
        let text = (txt || "").trim()
        if (text === "") return false
        try {
            const obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false
            if (obj.enabled !== undefined) root.widgetsEnabled = obj.enabled === true
            if (root.variants.indexOf(obj.variant) !== -1) root.variant = obj.variant
            if (root.orientations.indexOf(obj.orientation) !== -1) root.orientation = obj.orientation
            if (root.positions.indexOf(obj.position) !== -1) root.position = obj.position
            if (obj.showSeconds !== undefined) root.showSeconds = obj.showSeconds === true
            if (fromDefault) save()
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
            if (!root.applyConfigText(cfgFile.text(), false)) defaultCfgFile.reload()
        }
        onLoadFailed: function(error) { defaultCfgFile.reload() }
        onFileChanged: cfgFile.reload()
    }

    FileView {
        id: defaultCfgFile
        path: root.defaultConfigPath
        preload: false
        printErrors: false
        onLoaded: root.applyConfigText(defaultCfgFile.text(), true)
    }

    Process {
        id: saveProc
        command: ["bash", "-c", "true"]
        running: false
    }

    function save() {
        try {
            const obj = {
                configVersion: root.configVersion,
                enabled: root.widgetsEnabled,
                variant: root.variant,
                orientation: root.orientation,
                position: root.position,
                showSeconds: root.showSeconds
            }
            const json = JSON.stringify(obj).replace(/'/g, "'\\''")
            const dir = root.configDir.replace(/'/g, "'\\''")
            const path = root.configPath.replace(/'/g, "'\\''")
            saveProc.command = ["bash", "-lc", "mkdir -p '" + dir + "' && printf '%s' '" + json + "' > '" + path + "'"]
            saveProc.running = true
        } catch (e) {
        }
    }
}
