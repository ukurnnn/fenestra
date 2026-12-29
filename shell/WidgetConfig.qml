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

    // These are edit preferences; changing them never repositions existing widgets.
    property bool gridVisible: true
    property bool gridSnap: true
    property int gridSize: 32
    readonly property var gridSizes: [16, 24, 32, 48, 64]

    // Edit mode is transient; geometry is persisted in normalized screen coordinates.
    property var editOutputs: []
    readonly property bool editMode: editOutputs.length > 0
    Connections {
        target: Quickshell
        function onScreensChanged() {
            root.editOutputs = root.editOutputs.filter(output => output && Quickshell.screens.includes(output))
        }
    }
    signal placementStarting()
    signal placementFinished()
    property bool saveFailed: false
    property real clockX: 0.8
    property real clockY: 0.06
    property real statsX: 0.03
    property real statsY: 0.06
    property real clockScale: 1
    property real statsScale: 1

    readonly property var clockStyles: ["digital", "analog", "minimal"]
    readonly property var statsModes: ["rings", "graph", "minimal"]
    readonly property var orientations: ["row", "column"]
    readonly property var positions: ["top-left", "top-right", "bottom-left", "bottom-right"]

    readonly property string repoDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, ""))
    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string configDir: configHome + "/quickshell"
    readonly property string configPath: configDir + "/widget-config.json"
    readonly property string defaultConfigPath: repoDir + "/widget-config.default.json"
    readonly property int configVersion: 7

    function clamp01(v) { return Math.max(0, Math.min(1, v)) }
    function clampScale(v) { return Math.max(0.7, Math.min(1.8, v)) }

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
    function editOn(output) { return output ? editOutputs.includes(output) : editMode }
    function setEditMode(v, output) {
        // The global IPC still controls every connected output. A Studio
        // toggle raises only the selected desktop, never a neighbour.
        if (!output) editOutputs = v ? Quickshell.screens.slice() : []
        else if (v && !editOn(output)) editOutputs = editOutputs.concat([output])
        else if (!v) editOutputs = editOutputs.filter(o => o !== output)
    }
    function perScreen(output) {
        return !!output && (MonitorLayouts.custom || MonitorLayouts.screens.length > 1)
    }
    function gridOn(output) {
        return perScreen(output) ? MonitorLayouts.settings(output, "grid")
                                 : {visible:gridVisible, snap:gridSnap, size:gridSize}
    }
    function setGridVisible(v, output) {
        if (typeof v !== "boolean" || gridOn(output).visible === v) return
        if (perScreen(output)) MonitorLayouts.patch(output, "grid", {visible:v})
        else { gridVisible = v; save() }
    }
    function setGridSnap(v, output) {
        if (typeof v !== "boolean" || gridOn(output).snap === v) return
        if (perScreen(output)) MonitorLayouts.patch(output, "grid", {snap:v})
        else { gridSnap = v; save() }
    }
    function setGridSize(v, output) {
        if (!gridSizes.includes(v) || gridOn(output).size === v) return
        if (perScreen(output)) MonitorLayouts.patch(output, "grid", {size:v})
        else { gridSize = v; save() }
    }

    function previewCustomPosition(which, nx, ny) {
        if (which === "clock") {
            root.clockPosition = "custom"
            root.clockX = root.clamp01(nx)
            root.clockY = root.clamp01(ny)
        } else if (which === "stats") {
            root.statsPosition = "custom"
            root.statsX = root.clamp01(nx)
            root.statsY = root.clamp01(ny)
        }
    }
    function setCustomPosition(which, nx, ny) {
        root.previewCustomPosition(which, nx, ny)
        save()
    }
    function previewScale(which, v) {
        var scale = root.clampScale(v)
        if (which === "clock") root.clockScale = scale
        else if (which === "stats") root.statsScale = scale
    }
    function setClockScale(v) { root.previewScale("clock", v); save() }
    function setStatsScale(v) { root.previewScale("stats", v); save() }
    function resetPositions() {
        root.clockPosition = "top-right"
        root.statsPosition = "top-left"
        root.clockX = 0.8
        root.clockY = 0.06
        root.statsX = 0.03
        root.statsY = 0.06
        save()
    }

    IpcHandler {
        target: "widgetedit"
        function toggle(): void { root.setEditMode(!root.editMode) }
        function setEnabled(v: bool): void { root.setEditMode(v) }
        function reset(): void { root.resetPositions() }
    }

    function loadDefaults() {
        if (defaultCfgFile.preload) defaultCfgFile.reload()
        else defaultCfgFile.preload = true
    }

    function applyConfigText(txt, fromDefault) {
        let text = (txt || "").trim()
        if (text === "") return false
        try {
            const obj = JSON.parse(text)
            if (!obj || typeof obj !== "object" || Array.isArray(obj)) return false
            if (obj.configVersion !== root.configVersion) fromDefault = true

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
            if (root.positions.indexOf(obj.clockPosition) !== -1 || obj.clockPosition === "custom") root.clockPosition = obj.clockPosition
            if (obj.clockShowSeconds !== undefined) root.clockShowSeconds = obj.clockShowSeconds === true
            if (root.statsModes.indexOf(obj.statsMode) !== -1) root.statsMode = obj.statsMode
            if (root.orientations.indexOf(obj.statsOrientation) !== -1) root.statsOrientation = obj.statsOrientation
            if (root.positions.indexOf(obj.statsPosition) !== -1 || obj.statsPosition === "custom") root.statsPosition = obj.statsPosition
            if (typeof obj.clockX === "number") root.clockX = root.clamp01(obj.clockX)
            if (typeof obj.clockY === "number") root.clockY = root.clamp01(obj.clockY)
            if (typeof obj.statsX === "number") root.statsX = root.clamp01(obj.statsX)
            if (typeof obj.statsY === "number") root.statsY = root.clamp01(obj.statsY)
            if (typeof obj.clockScale === "number") root.clockScale = root.clampScale(obj.clockScale)
            if (typeof obj.statsScale === "number") root.statsScale = root.clampScale(obj.statsScale)

            // A v6 config has no grid preferences. Invalid values use the same
            // defaults on startup and on an external config replacement.
            root.gridVisible = typeof obj.gridVisible === "boolean" ? obj.gridVisible : true
            root.gridSnap = typeof obj.gridSnap === "boolean" ? obj.gridSnap : true
            root.gridSize = root.gridSizes.indexOf(obj.gridSize) !== -1 ? obj.gridSize : 32

            if (fromDefault) save()
            return true
        } catch (e) {
            return false
        }
    }

    FileView {
        id: cfgFile
        atomicWrites: true
        onSaved: root.saveFailed = false
        onSaveFailed: root.saveFailed = true
        path: root.configPath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            var txt = cfgFile.text()
            if (!root.applyConfigText(txt, false)) {
                ConfigGuard.reportBroken("widget-config.json", txt)
                root.loadDefaults()
            }
        }
        onLoadFailed: function(error) { root.loadDefaults() }
        onFileChanged: cfgFile.reload()
    }

    FileView {
        id: defaultCfgFile
        path: root.defaultConfigPath
        preload: false
        printErrors: false
        onLoaded: root.applyConfigText(defaultCfgFile.text(), true)
    }

    function save() {
        cfgFile.setText(JSON.stringify({
            configVersion: root.configVersion,
            gridVisible: root.gridVisible,
            gridSnap: root.gridSnap,
            gridSize: root.gridSize,
            clocksEnabled: root.clocksEnabled,
            clockStyle: root.clockStyle,
            clockPosition: root.clockPosition,
            clockShowSeconds: root.clockShowSeconds,
            statsEnabled: root.statsEnabled,
            statsMode: root.statsMode,
            statsOrientation: root.statsOrientation,
            statsPosition: root.statsPosition,
            clockX: root.clockX,
            clockY: root.clockY,
            statsX: root.statsX,
            statsY: root.statsY,
            clockScale: root.clockScale,
            statsScale: root.statsScale
        }, null, 2) + "\n")
    }
}
