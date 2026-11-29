pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    width: 0
    height: 0

    property bool clocksEnabled: true
    property string clockStyle: "digital"
    property string clockPosition: "top-right"
    property bool clockShowSeconds: true

    property bool statsEnabled: true
    property string statsMode: "rings"
    property string statsOrientation: "row"
    property string statsPosition: "top-left"
    property bool showNetwork: true
    property bool showTemperature: true

    readonly property var clockStyles: ["digital", "analog"]
    readonly property var statsModes: ["rings", "graph"]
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
    readonly property int configVersion: 3

    function setClocksEnabled(v) { root.clocksEnabled = v === true; save() }
    function setClockStyle(v) {
        if (root.clockStyles.indexOf(v) !== -1) { root.clockStyle = v; save() }
    }
    function setClockPosition(v) {
        if (root.positions.indexOf(v) !== -1) { root.clockPosition = v; save() }
    }
    function setClockShowSeconds(v) { root.clockShowSeconds = v === true; save() }
    function setStatsEnabled(v) { root.statsEnabled = v === true; save() }
    function setStatsMode(v) {
        if (root.statsModes.indexOf(v) !== -1) { root.statsMode = v; save() }
    }
    function setStatsOrientation(v) {
        if (root.orientations.indexOf(v) !== -1) { root.statsOrientation = v; save() }
    }
    function setStatsPosition(v) {
        if (root.positions.indexOf(v) !== -1) { root.statsPosition = v; save() }
    }
    function setShowNetwork(v) { root.showNetwork = v === true; save() }
    function setShowTemperature(v) { root.showTemperature = v === true; save() }

    function applyConfigText(txt, fromDefault) {
        let text = (txt || "").trim()
        if (text === "") return false
        try {
            const obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false

            // Migrate the old combined-widget schema without losing the user's choices.
            if (obj.enabled !== undefined) {
                root.clocksEnabled = obj.enabled === true
                root.statsEnabled = obj.enabled === true
            }
            if (obj.variant === "clocks") root.statsEnabled = false
            else if (obj.variant === "stats") {
                root.clocksEnabled = false
                if (root.positions.indexOf(obj.position) !== -1) root.statsPosition = obj.position
            }
            if (obj.showSeconds !== undefined) root.clockShowSeconds = obj.showSeconds === true
            if (root.positions.indexOf(obj.position) !== -1) root.clockPosition = obj.position
            if (root.orientations.indexOf(obj.orientation) !== -1) root.statsOrientation = obj.orientation

            // New per-panel keys take precedence over the migrated values.
            if (obj.clocksEnabled !== undefined) root.clocksEnabled = obj.clocksEnabled === true
            if (obj.statsEnabled !== undefined) root.statsEnabled = obj.statsEnabled === true
            if (root.clockStyles.indexOf(obj.clockStyle) !== -1) root.clockStyle = obj.clockStyle
            if (root.positions.indexOf(obj.clockPosition) !== -1) root.clockPosition = obj.clockPosition
            if (obj.clockShowSeconds !== undefined) root.clockShowSeconds = obj.clockShowSeconds === true
            if (root.statsModes.indexOf(obj.statsMode) !== -1) root.statsMode = obj.statsMode
            if (root.orientations.indexOf(obj.statsOrientation) !== -1) root.statsOrientation = obj.statsOrientation
            if (root.positions.indexOf(obj.statsPosition) !== -1) root.statsPosition = obj.statsPosition
            if (obj.showNetwork !== undefined) root.showNetwork = obj.showNetwork === true
            if (obj.showTemperature !== undefined) root.showTemperature = obj.showTemperature === true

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
                clocksEnabled: root.clocksEnabled,
                clockStyle: root.clockStyle,
                clockPosition: root.clockPosition,
                clockShowSeconds: root.clockShowSeconds,
                statsEnabled: root.statsEnabled,
                statsMode: root.statsMode,
                statsOrientation: root.statsOrientation,
                statsPosition: root.statsPosition,
                showNetwork: root.showNetwork,
                showTemperature: root.showTemperature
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
