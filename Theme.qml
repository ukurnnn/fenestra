pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    visible: false
    width: 0
    height: 0

    property var matugenColors: ({})

    readonly property string repoDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")
    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string cacheHome: {
        var xdg = Quickshell.env("XDG_CACHE_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.cache")
    }
    readonly property string configDir: configHome + "/quickshell"
    readonly property string cacheDir: cacheHome + "/quickshell"
    // matugen's quickshell template writes into the config dir by default.
    // The cache path is kept as a legacy fallback for older setups.
    readonly property string matugenColorsPath: configDir + "/matugen-colors.json"
    readonly property string legacyMatugenColorsPath: cacheDir + "/matugen-colors.json"
    readonly property string defaultMatugenColorsPath: repoDir + "/matugen-colors.default.json"

    function loadMatugenText(txt, fromDefault) {
        var text = (txt || "").trim()
        if (text === "") return false
        try {
            var obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false
            root.matugenColors = obj
            if (fromDefault) {
                // Seed cache from default; best-effort write.
                matugenSeedProc.command = ["bash", "-lc", "mkdir -p '" + root.cacheDir.replace(/'/g, "'\\''") + "' && [ -f '" + root.matugenColorsPath.replace(/'/g, "'\\''") + "' ] || cp '" + root.defaultMatugenColorsPath.replace(/'/g, "'\\''") + "' '" + root.matugenColorsPath.replace(/'/g, "'\\''") + "'"]
                matugenSeedProc.running = true
            }
            return true
        } catch (e) {
            return false
        }
    }

    property bool primaryColorsLoaded: false

    FileView {
        id: colorsFile
        path: root.matugenColorsPath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            if (root.loadMatugenText(colorsFile.text(), false)) {
                root.primaryColorsLoaded = true
            } else {
                root.primaryColorsLoaded = false
                legacyColorsFile.reload()
            }
        }
        onLoadFailed: function(error) {
            root.primaryColorsLoaded = false
            legacyColorsFile.reload()
        }
        onFileChanged: colorsFile.reload()
    }

    FileView {
        id: legacyColorsFile
        path: root.legacyMatugenColorsPath
        preload: false
        watchChanges: true
        printErrors: false

        onLoaded: {
            if (!root.primaryColorsLoaded)
                root.loadMatugenText(legacyColorsFile.text(), false)
        }
        onFileChanged: {
            if (!root.primaryColorsLoaded) legacyColorsFile.reload()
        }
    }

    FileView {
        id: defaultColorsFile
        path: root.defaultMatugenColorsPath
        preload: false
        printErrors: false
        onLoaded: { root.loadMatugenText(defaultColorsFile.text(), true) }
    }

    Process { id: matugenSeedProc; command: ["bash", "-c", "true"]; running: false }

    function reloadMatugenColors() {
        // Explicit reload after a preset is applied. FileView's watcher is
        // usually enough, but some writers replace the file atomically and
        // the change notification can be missed.
        colorsFile.reload()
        if (!root.primaryColorsLoaded)
            legacyColorsFile.reload()
    }

    function color(name) {
        return matugenColors[name] || fallbackColors[name] || "#cdd6f4"
    }

    readonly property var fallbackColors: ({
        bg: "#1e1e2e", surface: "#313244", surface1: "#45475a",
        overlay: "#6c7086", fg: "#cdd6f4", fgMuted: "#a6adc8",
        accent: "#89b4fa", accent2: "#b4befe", green: "#a6e3a1",
        yellow: "#f9e2af", orange: "#fab387", red: "#f38ba8",
        mauve: "#cba6f7", pink: "#f5c2e7", teal: "#94e2d5", sky: "#89dceb"
    })

    readonly property int uiRadius: 14
    readonly property color solidBg: Qt.rgba(11 / 255, 13 / 255, 20 / 255, 1)
    readonly property color solidSurface: Qt.rgba(18 / 255, 20 / 255, 29 / 255, 1)
    readonly property color solidSurface1: Qt.rgba(27 / 255, 30 / 255, 41 / 255, 1)
    readonly property color solidBorder: Qt.rgba(200 / 255, 207 / 255, 221 / 255, 0.18)
    readonly property color solidBorderStrong: Qt.rgba(223 / 255, 229 / 255, 241 / 255, 0.28)

    property color bg:        root.obsidianActive ? root.solidBg : color("bg")
    property color surface:   root.obsidianActive ? root.solidSurface : color("surface")
    property color surface1:  root.obsidianActive ? root.solidSurface1 : color("surface1")
    property color overlay:   color("overlay")
    property color fg:        color("fg")
    property color fgMuted:   color("fgMuted")
    property color accent:    color("accent")
    property color accent2:   color("accent2")
    property color green:     color("green")
    property color yellow:    color("yellow")
    property color orange:    color("orange")
    property color red:       color("red")
    property color mauve:     color("mauve")
    property color pink:      color("pink")
    property color teal:      color("teal")
    property color sky:       color("sky")

    property string uiStyle: "classic"
    readonly property bool obsidianActive: root.uiStyle === "obsidian"
    property bool glassEnabledSetting: true
    readonly property bool glassEnabled: root.uiStyle === "glass"
    property real glassOpacity: 1.0
    property real glassTint: 1.0
    property real glassHighlightStrength: 1.0
    property real glassBorderStrength: 1.0
    property real glassRefraction: 0.7
    property real glassEdgeWidth: 20
    property real glassAberration: 1.0
    property real glassBlurStrength: 0.7
    property real glassNoise: 0.0
    property bool glassBlur: true
    property bool sheenEnabled: true
    property int uiRevision: 0
    property string glassPreset: "balanced"

    property color mediaAccent: accent
    property bool mediaAccentActive: false

    readonly property string uiStylePath: configDir + "/ui-style.json"
    readonly property string defaultUiStylePath: repoDir + "/ui-style.default.json"
    readonly property int uiStyleVersion: 3

    function clampValue(v, lo, hi) {
        return Math.max(lo, Math.min(hi, Number(v)))
    }

    function migrateUiStyle(obj) {
        if (obj.uiStyle === "glass" || obj.uiStyle === "classic" || obj.uiStyle === "obsidian") return obj.uiStyle
        if (obj.glassPreset === "obsidian") return "obsidian"
        return obj.glassEnabled === true ? "glass" : "classic"
    }

    function applyUiStyleText(txt, fromDefault) {
        var text = (txt || "").trim()
        if (text === "") return false
        try {
            var obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false
            var v = obj.uiStyleVersion !== undefined ? parseInt(obj.uiStyleVersion) : 1
            if (isNaN(v) || v < 1) v = 1

            if (obj.glassEnabled !== undefined) root.glassEnabledSetting = obj.glassEnabled === true
            if (obj.glassOpacity !== undefined) root.glassOpacity = clampValue(obj.glassOpacity, 0.5, 1.6)
            if (obj.glassTint !== undefined) root.glassTint = clampValue(obj.glassTint, 0.4, 1.8)
            if (obj.glassHighlightStrength !== undefined) root.glassHighlightStrength = clampValue(obj.glassHighlightStrength, 0.0, 2.0)
            if (obj.glassBorderStrength !== undefined) root.glassBorderStrength = clampValue(obj.glassBorderStrength, 0.0, 2.0)
            if (obj.glassRefraction !== undefined) root.glassRefraction = clampValue(obj.glassRefraction, 0.0, 1.0)
            if (obj.glassEdgeWidth !== undefined) root.glassEdgeWidth = clampValue(obj.glassEdgeWidth, 8.0, 32.0)
            if (obj.glassAberration !== undefined) root.glassAberration = clampValue(obj.glassAberration, 0.0, 1.5)
            if (obj.glassBlurStrength !== undefined) root.glassBlurStrength = clampValue(obj.glassBlurStrength, 0.0, 1.0)
            if (obj.glassNoise !== undefined) root.glassNoise = clampValue(obj.glassNoise, 0.0, 0.1)
            if (obj.glassBlur !== undefined) root.glassBlur = obj.glassBlur === true
            if (obj.sheenEnabled !== undefined) root.sheenEnabled = obj.sheenEnabled === true
            if (obj.glassPreset !== undefined) root.glassPreset = String(obj.glassPreset)
            else root.glassPreset = "balanced"

            root.uiStyle = root.migrateUiStyle(obj)
            if (root.glassPreset === "obsidian") root.glassPreset = "balanced"

            if (fromDefault || v < root.uiStyleVersion) root.saveUiStyle()
            return true
        } catch (e) {
            return false
        }
    }

    FileView {
        id: uiStyleFile
        path: root.uiStylePath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            if (!root.applyUiStyleText(uiStyleFile.text(), false))
                defaultUiStyleFile.reload()
        }
        onLoadFailed: function(error) { defaultUiStyleFile.reload() }
        onFileChanged: uiStyleFile.reload()
    }

    FileView {
        id: defaultUiStyleFile
        path: root.defaultUiStylePath
        preload: false
        printErrors: false
        onLoaded: { root.applyUiStyleText(defaultUiStyleFile.text(), true) }
    }

    Process {
        id: uiStyleSaveProc
        command: ["bash", "-c", "true"]
        running: false
    }

    function uiStyleObject() {
        return {
            uiStyleVersion: root.uiStyleVersion,
            uiStyle: root.uiStyle,
            glassEnabled: root.glassEnabledSetting,
            glassOpacity: root.glassOpacity,
            glassTint: root.glassTint,
            glassHighlightStrength: root.glassHighlightStrength,
            glassBorderStrength: root.glassBorderStrength,
            glassRefraction: root.glassRefraction,
            glassEdgeWidth: root.glassEdgeWidth,
            glassAberration: root.glassAberration,
            glassBlurStrength: root.glassBlurStrength,
            glassNoise: root.glassNoise,
            glassBlur: root.glassBlur,
            sheenEnabled: root.sheenEnabled,
            glassPreset: root.glassPreset
        }
    }

    function saveUiStyle() {
        try {
            var json = JSON.stringify(uiStyleObject()).replace(/'/g, "'\\''")
            var dir = root.configDir.replace(/'/g, "'\\''")
            var path = root.uiStylePath.replace(/'/g, "'\\''")
            uiStyleSaveProc.command = ["bash", "-lc", "mkdir -p '" + dir + "' && printf '%s' '" + json + "' > '" + path + "'"]
            uiStyleSaveProc.running = true
        } catch (e) {
        }
    }

    function setGlassEnabled(v) {
        root.glassEnabledSetting = v === true
        saveUiStyle()
    }

    function setUiStyle(id) {
        root.uiStyle = (id === "glass" || id === "classic" || id === "obsidian") ? id : "glass"
        saveUiStyle()
    }

    function emphasis(active, focused, hovered) {
        if (active || focused) return root.accent
        if (hovered) return root.obsidianActive ? root.surface1 : root.accent
        return root.surface1
    }

    function hoverAccent() { return root.obsidianActive ? root.fg : root.accent }

    function setGlassOpacity(v) { root.glassOpacity = clampValue(v, 0.5, 1.6); root.glassPreset = ""; saveUiStyle() }
    function setGlassTint(v) { root.glassTint = clampValue(v, 0.4, 1.8); root.glassPreset = ""; saveUiStyle() }
    function setGlassHighlightStrength(v) { root.glassHighlightStrength = clampValue(v, 0.0, 2.0); root.glassPreset = ""; saveUiStyle() }
    function setGlassBorderStrength(v) { root.glassBorderStrength = clampValue(v, 0.0, 2.0); root.glassPreset = ""; saveUiStyle() }
    function setGlassRefraction(v) { root.glassRefraction = clampValue(v, 0.0, 1.0); root.glassPreset = ""; saveUiStyle() }
    function setGlassEdgeWidth(v) { root.glassEdgeWidth = clampValue(v, 8.0, 32.0); root.glassPreset = ""; saveUiStyle() }
    function setGlassAberration(v) { root.glassAberration = clampValue(v, 0.0, 1.5); root.glassPreset = ""; saveUiStyle() }
    function setGlassBlurStrength(v) { root.glassBlurStrength = clampValue(v, 0.0, 1.0); root.glassPreset = ""; saveUiStyle() }
    // Зерно композиторного размытия (niri blur.noise): 0 — выключено.
    // niri перечитывает конфиг сам при изменении файла.
    function setGlassNoise(v) {
        root.glassNoise = clampValue(v, 0.0, 0.1)
        saveUiStyle()
        applyNiriNoise()
    }
    function applyNiriNoise() {
        var val = root.glassNoise.toFixed(3)
        var cfg = root.configHome + "/niri/config.kdl"
        niriNoiseProc.command = ["bash", "-c",
            "sed -i -E 's/^([[:space:]]*noise[[:space:]]+)[0-9.]+[[:space:]]*$/\\1" + val + "/' '" + cfg + "'"]
        niriNoiseProc.running = true
    }
    property Process niriNoiseProc: Process { command: ["bash", "-c", "true"]; running: false }
    function setGlassBlur(v) { root.glassBlur = v === true; saveUiStyle() }
    function setSheenEnabled(v) { root.sheenEnabled = v === true; saveUiStyle() }

    function applyGlassPreset(id) {
        var known = (id === "light" || id === "balanced" || id === "strong")
        if (!known) id = "balanced"
        var p = { opacity: 1.0, tint: 1.0, highlight: 1.0, border: 1.0 }
        if (id === "light") p = { opacity: 0.75, tint: 0.65, highlight: 0.55, border: 0.6 }
        else if (id === "strong") p = { opacity: 1.25, tint: 1.5, highlight: 1.6, border: 1.35 }
        root.glassOpacity = clampValue(p.opacity, 0.5, 1.6)
        root.glassTint = clampValue(p.tint, 0.4, 1.8)
        root.glassHighlightStrength = clampValue(p.highlight, 0.0, 2.0)
        root.glassBorderStrength = clampValue(p.border, 0.0, 2.0)
        root.glassPreset = id
        if (known) saveUiStyle()
    }

    function mix(a, b, t) {
        t = Math.max(0, Math.min(1, t))
        return Qt.rgba(a.r * (1 - t) + b.r * t, a.g * (1 - t) + b.g * t, a.b * (1 - t) + b.b * t, 1)
    }

    function glassAlpha(base, extra) {
        var blurBoost = root.glassBlur ? 0.07 : 0
        return Math.max(0.04, Math.min(0.92, base * root.glassOpacity + (extra || 0) + blurBoost))
    }

    // Neutral Liquid Glass approximation: translucent fill, thin white rim,
    // specular top edge and soft depth. No accent tinting across styles.
    readonly property color glassNeutral: Qt.rgba(1, 1, 1, 1)

    function glassFill(base, amount, alpha) {
        var c = mix(base, glassNeutral, Math.min(0.55, amount * root.glassTint))
        return Qt.rgba(c.r, c.g, c.b, glassAlpha(alpha))
    }
    function glassLine(alpha) {
        return Qt.rgba(glassNeutral.r, glassNeutral.g, glassNeutral.b,
            Math.max(0, Math.min(0.9, alpha * root.glassBorderStrength * root.glassOpacity)))
    }
    function glassSpec(alpha) {
        return Qt.rgba(glassNeutral.r, glassNeutral.g, glassNeutral.b,
            Math.max(0, Math.min(0.8, alpha * root.glassHighlightStrength)))
    }

    property color glassPanel: root.obsidianActive ? root.solidSurface : (root.glassEnabled ? root.glassFill(surface, 0.10, 0.34) : bg)
    property color glassPanelStrong: root.obsidianActive ? root.solidSurface1 : (root.glassEnabled ? root.glassFill(surface1, 0.14, 0.42) : bg)
    property color glassCard: root.obsidianActive ? root.solidSurface : (root.glassEnabled ? root.glassFill(surface1, 0.08, 0.24) : surface)
    property color glassCardHover: root.obsidianActive ? root.solidSurface1 : (root.glassEnabled ? root.glassFill(surface1, 0.16, 0.32) : surface1)
    property color glassIsland: root.obsidianActive ? root.solidSurface : (root.glassEnabled ? root.glassFill(bg, 0.10, 0.30) : bg)
    property color glassBorder: root.obsidianActive ? root.solidBorder : (root.glassEnabled ? root.glassLine(0.22) : "transparent")
    property color glassBorderStrong: root.obsidianActive ? root.solidBorderStrong : (root.glassEnabled ? root.glassLine(0.34) : surface1)
    property color glassHighlight: root.obsidianActive ? "transparent" : (root.glassEnabled ? root.glassSpec(0.30) : "transparent")
    property color glassHighlightSoft: root.obsidianActive ? "transparent" : (root.glassEnabled ? root.glassSpec(0.16) : "transparent")
    readonly property color glassShadow: root.obsidianActive ? "transparent" : (root.glassEnabled ? Qt.rgba(0, 0, 0, Math.max(0, Math.min(0.6, 0.26 * root.glassOpacity))) : "transparent")
    readonly property color glassEdge: root.obsidianActive ? root.solidBorder : (root.glassEnabled ? root.glassLine(0.28) : "transparent")
    readonly property color glassInnerGlow: root.obsidianActive ? "transparent" : (root.glassEnabled ? root.glassSpec(0.22) : "transparent")
    readonly property color glassDepthShadow: root.obsidianActive ? "transparent" : (root.glassEnabled ? Qt.rgba(0, 0, 0, Math.min(0.5, 0.30 * root.glassOpacity)) : "transparent")
    readonly property color glassPanelSoft: root.obsidianActive ? root.solidSurface : (root.glassEnabled ? root.glassFill(surface, 0.06, 0.22) : surface)

    // Подложки элементов на стекле (плитки и карточки ЦУ, попапы): лёгкий
    // нейтральный белый без цветовой тонировки. В classic/obsidian — прежние цвета.
    property color chipFill: root.obsidianActive ? root.surface : (root.glassEnabled ? Qt.rgba(1, 1, 1, glassAlpha(0.06)) : root.surface)
    property color chipFillHover: root.obsidianActive ? root.surface1 : (root.glassEnabled ? Qt.rgba(1, 1, 1, glassAlpha(0.12)) : root.surface1)

    Behavior on chipFill       { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on chipFillHover  { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }

    Behavior on bg       { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on surface  { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on surface1 { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on overlay  { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on fg       { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on fgMuted  { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on accent   { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on accent2  { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on green    { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on yellow   { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on orange   { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on red      { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on mauve    { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on pink     { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on teal     { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    Behavior on sky      { ColorAnimation { duration: 250; easing.type: Easing.InOutQuad } }
    // Glass/media color behaviors disabled: they caused visible flicker in bar islands.

    property string current: "matugen"
    readonly property var themeNames: ["matugen"]
    readonly property var themeLabels: ({ matugen: "Matugen" })
    readonly property var allThemes: ({})
    readonly property bool isDark: true

    function setTheme(name) {}
    function cycle(step) {}
    function setMediaAccent(c, active) {
        root.mediaAccent = c
        root.mediaAccentActive = active === true
        root.uiRevision = (root.uiRevision + 1) % 1000000
    }
    function label(name) { return "Matugen" }
}
