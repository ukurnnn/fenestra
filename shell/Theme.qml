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

    readonly property string repoDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, ""))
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
        root._uiStyleSanitized = false
        try {
            let obj = JSON.parse(text)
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

    // A user must explicitly opt in per application. No polling, background
    // daemon, profile probing or external app restarts. Only committed colors
    // from the primary palette trigger a single debounced helper call.
    property bool appThemeAutoEnabled: false
    property string lastAppThemeSignature: ""
    function refreshAppThemeSync() { appThemeSyncState.reload() }
    function queueAppThemeSync() {
        if (!appThemeAutoEnabled || !primaryColorsLoaded) return
        const signature = JSON.stringify(matugenColors)
        if (signature !== lastAppThemeSignature) appThemeSyncTimer.restart()
    }
    onMatugenColorsChanged: Qt.callLater(refreshAppThemeSync)
    onPrimaryColorsLoadedChanged: queueAppThemeSync()
    FileView {
        id: appThemeSyncState
        path: root.configHome + "/fenestra/theme-sync/state.json"
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const next = JSON.parse(text())
                root.appThemeAutoEnabled = next.version === 1 && !!next.targets
                    && Object.values(next.targets).some(entry => entry.auto === true)
            } catch (_) { root.appThemeAutoEnabled = false }
            root.queueAppThemeSync()
        }
        onLoadFailed: _error => { root.appThemeAutoEnabled = false }
    }
    Timer {
        id: appThemeSyncTimer
        interval: 180
        onTriggered: {
            if (!root.appThemeAutoEnabled || !root.primaryColorsLoaded) return
            if (appThemeSyncProc.running) { restart(); return }
            const signature = JSON.stringify(root.matugenColors)
            if (signature === root.lastAppThemeSignature) return
            root.lastAppThemeSignature = signature
            appThemeSyncProc.running = true
        }
    }
    Process {
        id: appThemeSyncProc
        command: ["python3", "-I", "-B", "-S", root.repoDir + "/tools/app-theme-sync.py", "auto", "--palette", root.matugenColorsPath]
        running: false
        stdout: StdioCollector { id: appThemeSyncOutput }
        onExited: (code, _status) => {
            if (code !== 0) console.warn("Application color sync skipped:", appThemeSyncOutput.text)
            root.queueAppThemeSync()
        }
    }

    // Keep the studio's temporary appearance separate from persisted settings.
    property var studioDraft: null

    function color(name) {
        const palette = root.studioDraft?.preset?.palette ?? root.matugenColors
        return palette[name] || fallbackColors[name] || "#cdd6f4"
    }

    readonly property var fallbackColors: ({
        bg: "#1e1e2e", surface: "#313244", surface1: "#45475a",
        overlay: "#6c7086", fg: "#cdd6f4", fgMuted: "#a6adc8",
        accent: "#89b4fa", accent2: "#b4befe", green: "#a6e3a1",
        yellow: "#f9e2af", orange: "#fab387", red: "#f38ba8",
        mauve: "#cba6f7", pink: "#f5c2e7", teal: "#94e2d5", sky: "#89dceb"
    })

    // Material surfaces inherit the palette hue, with separate tone levels
    // for the canvas, cards, and interactive controls.
    readonly property color paletteBg: color("bg")
    readonly property color paletteAccent: color("accent")
    readonly property bool materialLight: paletteBg.hslLightness >= 0.5
    readonly property color materialSeed: paletteAccent.hslSaturation < 0.08 ? "#6750a4" : paletteAccent
    function tone(light, dark, saturation) {
        return Qt.hsla(materialSeed.hslHue, saturation, materialLight ? light : dark, 1)
    }
    // Generated palettes retain perceptual Material roles. Older and custom
    // palettes keep their existing HSL-derived Material styling.
    readonly property var activePalette: root.studioDraft?.preset?.palette ?? root.matugenColors
    readonly property bool nativeMaterialRoles: ["materialBorder", "materialPrimaryContainer",
        "materialOnPrimaryContainer", "materialOnPrimary", "bg", "surface", "surface1", "fg",
        "fgMuted", "accent", "accent2", "overlay"].every(k => /^#[0-9a-fA-F]{6}$/.test(activePalette[k] || ""))
    function materialRole(name, fallback) {
        return nativeMaterialRoles ? activePalette[name] : fallback
    }
    readonly property color solidBg: materialRole("bg", tone(0.984, 0.072, 0.18))
    readonly property color solidSurface: materialRole("surface", tone(0.949, 0.118, 0.16))
    readonly property color solidSurface1: materialRole("surface1", tone(0.907, 0.173, 0.16))
    readonly property color solidBorder: materialRole("materialBorder", tone(0.813, 0.30, 0.12))
    readonly property color solidBorderStrong: materialRole("overlay", tone(0.48, 0.62, 0.10))
    readonly property color primaryContainer: materialRole("materialPrimaryContainer", tone(0.88, 0.254, 0.46))
    readonly property color containerInk: materialRole("materialOnPrimaryContainer", tone(0.18, 0.917, 0.56))
    readonly property color materialPrimary: materialRole("accent", tone(0.265, 0.803, Math.min(0.7, materialSeed.hslSaturation)))

    property color bg:        materialActive ? solidBg : paletteBg
    property color surface:   materialActive ? solidSurface : color("surface")
    property color surface1:  materialActive ? solidSurface1 : color("surface1")
    property color overlay:   materialActive ? solidBorderStrong : color("overlay")
    property color fg:        materialActive ? materialRole("fg", tone(0.12, 0.925, 0.12)) : color("fg")
    property color fgMuted:   materialActive ? materialRole("fgMuted", tone(0.326, 0.762, 0.10)) : color("fgMuted")
    property color accent:    materialActive ? materialPrimary : paletteAccent
    property color accent2:   materialActive ? materialRole("accent2", tone(0.31, 0.765, 0.25)) : color("accent2")
    property color green:     color("green")
    property color yellow:    color("yellow")
    property color orange:    color("orange")
    property color red:       color("red")
    property color mauve:     color("mauve")
    property color pink:      color("pink")
    property color teal:      color("teal")
    property color sky:       color("sky")

    property string uiStyle: "classic"
    readonly property string renderStyle: root.studioDraft?.style || AutomationService.style || root.uiStyle
    readonly property bool materialActive: root.renderStyle === "material"
    readonly property bool glassEnabled: root.renderStyle === "glass"
    property real glassOpacity: 0.75
    // Actual runtime capability is distinct from requesting a blur region.
    // The old explicit opt-in still supports the pre-v2 Settings-only layer.
    readonly property bool nativeGlassAvailable: glassEnabled && glassBlur
        && CompositorService.nativeGlassAvailable === true
    readonly property bool legacySettingsRefraction: glassEnabled && glassBlur
        && fg.hslLightness > 0.5 && Quickshell.env("FENESTRA_NIRI_GLASS") === "1"
        && CompositorService.compositorId === "niri"
    readonly property bool controlCenterRefraction: nativeGlassAvailable || legacySettingsRefraction
    property real glassHighlightStrength: 1.0
    property real glassBorderStrength: 1.0
    property bool glassBlur: true
    property bool glassAdaptive: true
    // Keep the persisted .5..1 value and file format compatible with older
    // releases and backups. Only the explicit manual mode exposes it as
    // direct film opacity (.10..1); auto mode keeps the original density.
    readonly property bool glassManual: glassEnabled && !glassAdaptive
    readonly property real glassManualCoverage: Math.max(0.10, Math.min(1,
        0.10 + (root.glassOpacity - 0.5) * 1.8))
    // Use the palette as a brightness estimate without capturing the desktop.
    readonly property real glassDensity: {
        if (!root.glassAdaptive) return root.glassOpacity
        const luma = root.bg.r * 0.213 + root.bg.g * 0.715 + root.bg.b * 0.072
        const contrast = root.fg.hslLightness > 0.5 ? 1 - luma : luma
        return Math.min(1, root.glassOpacity * (1.18 - 0.24 * contrast + (root.glassBlur ? 0 : 0.12)))
    }
    // Keep the legacy key as the stored master switch (including old
    // profiles and presets). A reduced-motion scenario does not overwrite it.
    property bool sheenEnabled: true
    property string motionProfile: "standard"
    property real motionSpeed: 1.0
    readonly property var motionProfiles: ["calm", "standard", "expressive", "reduced"]
    readonly property real minMotionSpeed: 0.5
    readonly property real maxMotionSpeed: 2.0
    readonly property bool motionReduced: motionProfile === "reduced" || AutomationService.reduceMotion
    readonly property bool motionEnabled: sheenEnabled && !motionReduced
    readonly property real effectiveMotionSpeed: normalizeMotionSpeed(motionSpeed)
    // Only multiply visual travel/feedback amplitudes. Keep opacity and
    // layout endpoints unchanged and use monotonic curves for color/opacity.
    readonly property real motionIntensity: !motionEnabled ? 0
        : motionProfile === "calm" ? 0.55 : motionProfile === "expressive" ? 1.30 : 1
    readonly property real motionOvershoot: !motionEnabled ? 0
        : motionProfile === "calm" ? 0.20 : motionProfile === "expressive" ? 1.10 : 0.70
    readonly property real motionDurationFactor: motionProfile === "calm" ? 0.90
        : motionProfile === "expressive" ? 1.12 : 1
    function normalizeMotionSpeed(value) {
        return typeof value === "number" && Number.isFinite(value)
            ? Math.max(minMotionSpeed, Math.min(maxMotionSpeed, value)) : 1
    }
    function motionDuration(baseMs) {
        if (!motionEnabled || typeof baseMs !== "number" || !Number.isFinite(baseMs) || baseMs <= 0) return 0
        return Math.max(1, Math.min(1200, Math.round(baseMs * motionDurationFactor / effectiveMotionSpeed)))
    }
    // Expressive spatial motion can overshoot. Keep opacity and color monotonic.
    readonly property bool materialMotion: materialActive && motionEnabled
    readonly property int materialSpatial: materialMotion ? motionDuration(300) : 0
    readonly property int materialFast: materialMotion ? motionDuration(220) : 0
    readonly property int materialFade: materialMotion ? motionDuration(75) : 0
    readonly property int popupRadius: materialActive ? 24 : glassEnabled ? 18 : 8
    readonly property int popupInset: 16
    readonly property real popupWidthScale: Math.max(1, Math.min(1.35, 1 + (FontConfig.scale - 1) * 0.7))
    readonly property int motionFeedback: motionDuration(140)
    readonly property int motionExit: motionDuration(120)
    readonly property int motionEnter: motionDuration(200)
    readonly property int motionLayout: motionDuration(260)
    readonly property int motionPalette: motionDuration(250)
    // Bound the lightest/darkest possible fill even on contrasting windows.
    // The stronger refraction profile keeps its original, more opaque tint.
    readonly property color tileGlassAccent: Qt.tint(accent, (controlCenterRefraction && glassPanelLightInk) ? "#90ffffff" : "#a8ffffff")
    readonly property color tileSelectedFill: materialActive ? primaryContainer
        : glassEnabled ? glassTint(tileGlassAccent, (controlCenterRefraction && glassPanelLightInk) ? 0.94 : 0.84) : accent
    readonly property color tileSelectedInk: materialActive ? containerInk : glassEnabled ? "#101725" : bg
    // At low density, add contrast under controls only. Keep the rest of the panel clear.
    readonly property bool tileLightText: luminance(bg) < 0.18
    readonly property real tileBacking: {
        if (!glassEnabled) return 0
        const base = Math.max(0, 0.74 - glassDensity) * 1.6
        // Mid-tone palettes need a local scrim even at high panel density.
        const level = luminance(bg)
        return level > 0.04 && level < 0.65 ? Math.max(base, 0.54) : base
    }
    function tileFill(selected, hovered) {
        if (selected) return tileSelectedFill
        if (glassManual) return glassControlFill(hovered)
        if (controlCenterRefraction && glassPanelLightInk) return hovered ? "#86081321" : "#50081321"
        if (tileBacking > 0) {
            const shade = tileLightText ? 0 : 1
            return Qt.rgba(shade, shade, shade, tileBacking + (hovered ? 0.10 : 0))
        }
        return hovered ? emphasis(false, false, true) : chipFill
    }

    function linearChannel(v) {
        return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
    }

    function luminance(c) {
        return 0.2126 * linearChannel(c.r) + 0.7152 * linearChannel(c.g) + 0.0722 * linearChannel(c.b)
    }

    // Follow the rendered fill during ColorAnimation, including intermediate tones.
    function readableInk(preferred, fill) {
        const a = luminance(preferred)
        const b = luminance(fill)
        if (Math.max(a, b) + 0.05 >= 4.55 * (Math.min(a, b) + 0.05)) return preferred
        return b > 0.179 ? "#000000" : "#ffffff"
    }

    function tileInk(selected, hovered, secondary, fill) {
        if (glassEnabled) return selected ? tileSelectedInk : tileLightText ? "#ffffff" : "#101725"
        const preferred = selected ? tileSelectedInk : hovered && !materialActive ? accentInk : secondary ? fgMuted : fg
        return readableInk(preferred, fill)
    }

    // A custom accent can match the control fill. Use its readable ink on
    // translucent glass (actual backdrop unknown) or contrast-check the accent.
    function controlFocusInk(fill, ink) {
        return glassEnabled ? ink : readableInk(accent, fill)
    }

    readonly property real tileRadius: materialActive ? 16 : glassEnabled ? 14 : 7
    readonly property real disabledOpacity: 0.58
    readonly property int controlInset: 12
    readonly property int focusWidth: 2
    readonly property real tileHoverScale: (glassEnabled || materialActive) ? 1 + 0.014 * motionIntensity : 1
    readonly property real tilePressScale: 1 - 0.034 * motionIntensity

    property int uiRevision: 0
    property string glassPreset: "balanced"

    property color mediaAccent: accent
    property bool mediaAccentActive: false

    readonly property string uiStylePath: configDir + "/ui-style.json"
    readonly property string defaultUiStylePath: repoDir + "/ui-style.default.json"
    readonly property int uiStyleVersion: 7

    function clampValue(v, lo, hi) {
        return Math.max(lo, Math.min(hi, Number(v)))
    }

    // Число из конфига: не число/NaN/вне диапазона — дефолт (не «обрезаем»
    // молча, иначе старые ключи вроде Кромки=800% превращаются в 100%).
    property bool _uiStyleSanitized: false
    function readGlassNumber(obj, key, def, lo, hi) {
        var raw = obj[key]
        if (raw === undefined) return def
        if (typeof raw !== "number" || !isFinite(raw) || raw < lo || raw > hi) {
            root._uiStyleSanitized = true
            return def
        }
        return raw
    }

    function migrateUiStyle(obj) {
        if (obj.uiStyle === "glass" || obj.uiStyle === "classic" || obj.uiStyle === "material") return obj.uiStyle
        if (obj.uiStyle === "obsidian" || obj.glassPreset === "obsidian") return "material"
        return obj.glassEnabled === true ? "glass" : "classic"
    }

    function applyUiStyleText(txt, fromDefault) {
        var text = (txt || "").trim()
        if (text === "") return false
        root._uiStyleSanitized = false
        try {
            let obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false
            let v = obj.uiStyleVersion !== undefined ? parseInt(obj.uiStyleVersion) : 1
            if (isNaN(v) || v < 1) {
                v = 1
                root._uiStyleSanitized = true
            }
            if (obj.uiStyle !== undefined && obj.uiStyle !== "glass"
                    && obj.uiStyle !== "classic" && obj.uiStyle !== "material")
                root._uiStyleSanitized = true

            // v3 → v4: убраны зерно, сила размытия и px-ширина кромки;
            // старые ключи игнорируются, параметры сбрасываются на дефолты.
            // v5 → v6: убраны линза и копия обоев (glassRefraction,
            // glassAberration молча игнорируются) — стекло нативное, поверх
            // blur композитора.
            if (v < 4) {
                root.glassOpacity = 0.75
                root.glassHighlightStrength = 1.0
                root.glassBorderStrength = 1.0
                root.glassPreset = "balanced"
            } else {
                root.glassOpacity = readGlassNumber(obj, "glassOpacity", 0.75, 0.5, 1.0)
                root.glassHighlightStrength = readGlassNumber(obj, "glassHighlightStrength", 1.0, 0.0, 1.0)
                root.glassBorderStrength = readGlassNumber(obj, "glassBorderStrength", 1.0, 0.0, 1.0)
                let preset = obj.glassPreset !== undefined ? String(obj.glassPreset) : ""
                let presetValid = (preset === "light" || preset === "balanced" || preset === "strong" || preset === "")
                if (obj.glassPreset !== undefined && !presetValid) root._uiStyleSanitized = true
                root.glassPreset = presetValid ? preset : "balanced"
            }
            root.glassAdaptive = obj.glassAdaptive !== false
            if (obj.glassBlur !== undefined) {
                if (typeof obj.glassBlur === "boolean") root.glassBlur = obj.glassBlur
                else {
                    root.glassBlur = true
                    root._uiStyleSanitized = true
                }
            }
            root.sheenEnabled = obj.sheenEnabled !== false
            if (obj.sheenEnabled !== undefined && typeof obj.sheenEnabled !== "boolean") root._uiStyleSanitized = true
            // v6 → v7 adds the profile and playback speed without changing
            // the stored master switch. Missing fields are the old motion.
            const validProfile = root.motionProfiles.includes(obj.motionProfile)
            if (obj.motionProfile !== undefined && !validProfile) root._uiStyleSanitized = true
            root.motionProfile = validProfile ? obj.motionProfile : "standard"
            root.motionSpeed = readGlassNumber(obj, "motionSpeed", 1, root.minMotionSpeed, root.maxMotionSpeed)

            root.uiStyle = root.migrateUiStyle(obj)

            if (fromDefault || v < root.uiStyleVersion || root._uiStyleSanitized) root.saveUiStyle()
            return true
        } catch (e) {
            return false
        }
    }

    function loadDefaultUiStyle() {
        if (defaultUiStyleFile.preload) defaultUiStyleFile.reload()
        else defaultUiStyleFile.preload = true
    }

    // A previous local style write can notify the watcher during the next
    // slider's debounce. Ignore only that exact echo, never another edit.
    property string _lastStyleWrite: ""
    FileView {
        id: uiStyleFile
        atomicWrites: true
        onSaveFailed: error => {
            root._lastStyleWrite = ""
            console.warn("Cannot save ui-style.json", error)
        }
        path: root.uiStylePath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            var txt = uiStyleFile.text()
            if (sliderSave.running && txt === root._lastStyleWrite) return
            if (txt !== root._lastStyleWrite) root._lastStyleWrite = ""
            if (!root.applyUiStyleText(txt, false)) {
                ConfigGuard.reportBroken("ui-style.json", txt)
                root.loadDefaultUiStyle()
            } else if (root._uiStyleSanitized) {
                ConfigGuard.reportSanitized("ui-style.json")
            }
        }
        onLoadFailed: function(error) { ensureStyleDir.running = true }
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
        id: ensureStyleDir
        command: ["mkdir", "-p", root.configDir]
        onExited: root.loadDefaultUiStyle()
    }

    function uiStyleObject() {
        return {
            uiStyleVersion: root.uiStyleVersion,
            uiStyle: root.uiStyle,
            glassOpacity: root.glassOpacity,
            glassHighlightStrength: root.glassHighlightStrength,
            glassBorderStrength: root.glassBorderStrength,
            glassBlur: root.glassBlur,
            glassAdaptive: root.glassAdaptive,
            sheenEnabled: root.sheenEnabled,
            motionProfile: root.motionProfile,
            motionSpeed: root.normalizeMotionSpeed(root.motionSpeed),
            glassPreset: root.glassPreset
        }
    }

    // Sliders update the preview immediately. Persist only the last position.
    Timer {
        id: sliderSave
        interval: 120
        onTriggered: root.saveUiStyle()
    }

    function saveUiStyle() {
        sliderSave.stop()
        root._lastStyleWrite = JSON.stringify(uiStyleObject(), null, 2) + "\n"
        uiStyleFile.setText(root._lastStyleWrite)
    }

    function setUiStyle(id) {
        AutomationService.manual("style")
        root.uiStyle = (id === "glass" || id === "classic" || id === "material") ? id : "glass"
        saveUiStyle()
    }

    function emphasis(active, focused, hovered) {
        if (root.glassEnabled) {
            if (root.glassManual) return active || focused ? root.glassAccentControlFill(hovered)
                : root.glassControlFill(hovered)
            // Стекло: активное состояние — тонированное стекло, наведение —
            // более светлое прозрачное стекло; сплошной акцент не используется.
            if (active || focused)
                return Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.42)
            if (hovered)
                return glassFilm(0.16)
            return root.chipFill
        }
        if (active || focused) return root.accent
        if (hovered) return root.materialActive ? root.chipFillHover : root.accent
        return root.surface1
    }

    // Цвет текста/иконки на акцентной заливке: в классике тёмный на сплошном
    // акценте, в стекле — светлый (заливка полупрозрачная).
    readonly property color accentInk: root.glassManual ? root.glassPanelInk
        : root.glassEnabled ? root.fg : root.materialRole("materialOnPrimary", root.bg)

    // Полупрозрачный цвет для стеклянных заливок (акцент, опасные действия).
    function glassTint(c, alpha) {
        return Qt.rgba(c.r, c.g, c.b, Math.max(0, Math.min(1, alpha)))
    }

    // Заливка основной кнопки: в стекле — полупрозрачное тонированное
    // стекло, в classic/material — сплошной акцент.
    function accentButton(hovered) {
        if (root.glassManual) return root.glassAccentControlFill(hovered)
        var c = hovered ? root.accent2 : root.accent
        return root.glassEnabled
            ? Qt.rgba(c.r, c.g, c.b, hovered ? 0.55 : 0.42)
            : c
    }

    // Заливка наведения на нейтральную кнопку: в стекле — светлое стекло,
    // в classic/material — акцент.
    function hoverButton() {
        if (root.glassManual) return root.glassControlFill(true)
        return root.glassEnabled
            ? glassFilm(0.16)
            : root.accent
    }

    // Заливка опасной кнопки (сброс, удаление): в стекле — прозрачный красный.
    function dangerButton(hovered) {
        return root.glassEnabled
            ? Qt.rgba(root.red.r, root.red.g, root.red.b, hovered ? 0.62 : 0.48)
            : (hovered ? Qt.darker(root.red, 1.12) : root.red)
    }

    function hoverAccent() { return root.materialActive ? root.fg : root.accent }

    function setGlassOpacity(v) { root.glassOpacity = clampValue(v, 0.5, 1.0); root.glassPreset = ""; sliderSave.restart() }
    function setGlassHighlightStrength(v) { root.glassHighlightStrength = clampValue(v, 0.0, 1.0); root.glassPreset = ""; sliderSave.restart() }
    function setGlassBorderStrength(v) { root.glassBorderStrength = clampValue(v, 0.0, 1.0); root.glassPreset = ""; sliderSave.restart() }
    function setGlassManualCoverage(v) {
        setGlassOpacity(0.5 + (clampValue(v,0.10,1)-0.10)/1.8)
    }
    function setGlassAdaptive(v) {
        if (root.glassAdaptive === (v === true)) return
        root.glassAdaptive = v === true
        root.glassPreset = ""
        saveUiStyle()
    }
    function setGlassBlur(v) { root.glassBlur = v === true; saveUiStyle() }
    function setSheenEnabled(v) { AutomationService.manual("motion"); root.sheenEnabled = v === true; saveUiStyle() }
    function setMotionProfile(id) {
        const profile = root.motionProfiles.includes(id) ? id : "standard"
        if (root.motionProfile === profile) return
        root.motionProfile = profile
        // Selecting a playback preference is not an implicit override of
        // an active reduced-motion scenario or the disabled master switch.
        saveUiStyle()
    }
    function setMotionSpeed(value) {
        const speed = normalizeMotionSpeed(value)
        if (root.motionSpeed === speed) return
        root.motionSpeed = speed
        sliderSave.restart() // Reuse the existing, one-shot style debounce.
    }
    function resetMotion() {
        root.sheenEnabled = true
        root.motionProfile = "standard"
        root.motionSpeed = 1
        saveUiStyle()
    }

    function applyGlassPreset(id) {
        var known = (id === "light" || id === "balanced" || id === "strong")
        if (!known) id = "balanced"
        var p = { opacity: 0.75, highlight: 0.9, border: 0.9 }
        if (id === "light") p = { opacity: 0.55, highlight: 1.0, border: 0.85 }
        else if (id === "strong") p = { opacity: 1.0, highlight: 1.0, border: 1.0 }
        root.glassOpacity = clampValue(p.opacity, 0.5, 1.0)
        root.glassHighlightStrength = clampValue(p.highlight, 0.0, 1.0)
        root.glassBorderStrength = clampValue(p.border, 0.0, 1.0)
        // The existing Light ID is the explicit Clear preset. The other
        // presets restore automatic contrast, so it is easy to return.
        root.glassAdaptive = id !== "light"
        root.glassPreset = id
        if (known) saveUiStyle()
    }

    // Optics and legibility are independent. The compositor owns bending
    // and blur; these are only film, physical edge-light and readable ink.
    // No desktop sample or wallpaper approximation enters this calculation.
    readonly property bool glassPanelLightInk: luminance(bg) < 0.18
    readonly property real glassInkPole: glassPanelLightInk ? 1 : 0
    readonly property color glassNeutral: glassPanelLightInk ? "white" : "#172334"

    function glassFillAlpha(amount) {
        return Math.max(0, Math.min(0.16, amount * root.glassOpacity))
    }
    function glassLine(alpha) {
        return Qt.rgba(glassNeutral.r, glassNeutral.g, glassNeutral.b,
            Math.max(0, Math.min(0.9, alpha * root.glassBorderStrength)))
    }
    function glassDarkLine(alpha) {
        return Qt.rgba(0, 0, 0,
            Math.max(0, Math.min(0.6, alpha * root.glassBorderStrength)))
    }
    function glassSpec(alpha) {
        return Qt.rgba(1, 1, 1,
            Math.max(0, Math.min(0.8, alpha * root.glassHighlightStrength)))
    }
    function glassFilm(amount) {
        return Qt.rgba(glassNeutral.r, glassNeutral.g, glassNeutral.b, glassFillAlpha(amount))
    }

    // Tint the film toward the palette, not the wallpaper. A dark film
    // has a blue-black absorption and a light film stays milky neutral.
    readonly property color glassPanelTone: {
        const neutral = glassPanelLightInk ? Qt.rgba(0.018, 0.027, 0.045, 1)
            : Qt.rgba(0.98, 0.985, 0.995, 1)
        const mix = glassAdaptive ? 0.72 : 0.54
        return Qt.rgba(bg.r * mix + neutral.r * (1-mix),
            bg.g * mix + neutral.g * (1-mix), bg.b * mix + neutral.b * (1-mix), 1)
    }

    // In straight sRGB, black and white bound every possible backdrop.
    // These functions never assert that a compositor actually blurs.
    function glassComposite(tone, amount, pole) {
        return Qt.rgba(tone.r*amount + pole*(1-amount), tone.g*amount + pole*(1-amount),
            tone.b*amount + pole*(1-amount), 1)
    }
    function glassContrast(ink, backing) {
        const a = luminance(ink), b = luminance(backing)
        return (Math.max(a,b)+0.05)/(Math.min(a,b)+0.05)
    }
    function glassAgainstBoth(ink, tone, amount) {
        // If ink lies between the two extremes, some background is equal
        // to it. Do not treat high endpoint ratios as sufficient.
        const level = luminance(ink)
        const lo = luminance(glassComposite(tone, amount, 0))
        const hi = luminance(glassComposite(tone, amount, 1))
        if (level > lo && level < hi) return 1
        return Math.min(glassContrast(ink, glassComposite(tone, amount, 0)),
                        glassContrast(ink, glassComposite(tone, amount, 1)))
    }
    function glassMinimumCoverage(tone, primary, secondary, desired) {
        // Preserve the actual palette inks when possible; unusual mid-tone
        // custom palettes get a bounded readable replacement rather than
        // an arbitrarily opaque card. Cost is per palette change, not frame.
        const pole = glassInkPole
        const safe = Qt.rgba(pole, pole, pole, 1)
        const p = glassAgainstBoth(primary, tone, 1) >= 4.65 ? primary : safe
        const m = glassAgainstBoth(secondary, tone, 1) >= 4.65 ? secondary : safe
        let amount = Math.max(0, Math.min(1, desired))
        for (let i=0; i<24 && amount<1; ++i) {
            if (glassAgainstBoth(p,tone,amount) >= 4.65 &&
                    glassAgainstBoth(m,tone,amount) >= 4.65) break
            amount = Math.min(1, amount + 0.02)
        }
        return amount
    }
    readonly property real glassPanelCoverageFloor: glassMinimumCoverage(glassPanelTone, fg, fgMuted, 0.50)
    readonly property real glassNativePanelCoverage: glassManual ? glassManualCoverage
        : Math.min(1, Math.max(glassPanelCoverageFloor, 0.52 + 0.32*glassDensity,
            glassPanelCoverageFloor + Math.max(0, glassDensity - 0.74)*0.42))
    readonly property real glassFallbackPanelCoverage: glassManual ? glassManualCoverage
        : Math.min(1, Math.max(glassNativePanelCoverage, 0.65 + 0.28*glassDensity))
    // Clear glass deliberately relinquishes arbitrary-backdrop contrast at
    // the outer face. Dense controls receive only the additional local
    // coverage needed over that face. Ink remains anchored to the protected
    // control/card reference rather than switching based on an unseen image.
    readonly property real glassInkCoverage: glassManual ? glassPanelCoverageFloor : glassNativePanelCoverage
    readonly property real glassLocalControlCoverage: glassManualCoverage >= 1 ? 0
        : Math.max(0, Math.min(1, (glassPanelCoverageFloor-glassManualCoverage)/(1-glassManualCoverage)))
    function glassControlFill(hovered) {
        const amount = Math.max(glassLocalControlCoverage, glassFillAlpha(hovered ? 0.14 : 0.075))
        return glassTint(glassPanelTone, Math.min(1, amount + (hovered ? 0.085 : 0)))
    }
    function glassAccentControlFill(hovered) {
        // The conventional accentInk is also used on hovered neutral
        // controls. Keep the same polarity for both, then make an active
        // control denser; a slight accent pigment only survives if the
        // opaque colour itself preserves the public reading ink.
        let tone = Qt.tint(glassPanelTone, glassTint(accent, 0.10))
        if (glassContrast(glassPanelInk, tone) < 4.65) tone = glassPanelTone
        let amount = Math.max(glassLocalControlCoverage, glassMinimumCoverage(tone, glassPanelInk, glassPanelInk, 0.87))
        if (hovered) amount = Math.min(1, amount + 0.055)
        return glassTint(tone, amount)
    }
    function glassPanelBacking(backed) {
        if (!glassEnabled) return materialActive ? solidBg : bg
        return glassTint(glassPanelTone, backed ? glassNativePanelCoverage : glassFallbackPanelCoverage)
    }
    // Preserve warning hues instead of discarding them at low contrast.
    function glassSafeInk(preferred, tone, amount) {
        if (glassAgainstBoth(preferred, tone, amount) >= 4.65) return preferred
        const pole = glassInkPole
        for (let i=1; i<=20; ++i) {
            const t=i/20
            const ink=Qt.rgba(preferred.r*(1-t)+pole*t, preferred.g*(1-t)+pole*t,
                              preferred.b*(1-t)+pole*t, 1)
            if (glassAgainstBoth(ink,tone,amount) >= 4.65) return ink
        }
        // Unusual pale or mid-tone custom themes can require the other
        // pole. This is a conservative fallback, never an invented tint.
        const white = Qt.rgba(1,1,1,1), black = Qt.rgba(0,0,0,1)
        return glassAgainstBoth(white,tone,amount) >= glassAgainstBoth(black,tone,amount) ? white : black
    }
    readonly property color glassPanelInk: glassEnabled
        ? glassSafeInk(fg, glassPanelTone, glassInkCoverage) : fg
    readonly property color glassPanelMutedInk: glassEnabled
        ? glassSafeInk(fgMuted, glassPanelTone, glassInkCoverage) : fgMuted
    readonly property color glassPanelAccentInk: glassEnabled
        ? glassSafeInk(accent, glassPanelTone, glassInkCoverage) : accent

    // Face pigment for compact standalone chrome. Explicit dense consumer
    // fills (e.g. bar glyph contrast) stay intact. Thin decorative cards do
    // not use this function; their nested film is passed through untouched.
    function glassChromeBacking(tint, backed) {
        if (!glassEnabled) return tint
        if (glassManual) {
            // Compact bar pigments already carry the desired alpha. A thin
            // default chrome pigment instead gets the palette's film tone.
            return glassTint(tint.a <= 0.16 ? glassPanelTone : tint, glassManualCoverage)
        }
        if (tint.a >= 0.50) return tint
        const amount = (backed ? 0.26 : 0.36) + 0.20*glassDensity
        const out = tint.a + amount*(1-tint.a)
        return Qt.rgba((tint.r*tint.a + glassPanelTone.r*amount*(1-tint.a))/out,
            (tint.g*tint.a + glassPanelTone.g*amount*(1-tint.a))/out,
            (tint.b*tint.a + glassPanelTone.b*amount*(1-tint.a))/out, out)
    }

    property color glassPanel: root.materialActive ? root.solidBg : (root.glassEnabled ? glassFilm(0.08) : bg)
    property color glassPanelStrong: root.materialActive ? root.solidSurface : (root.glassEnabled ? glassFilm(0.14) : bg)
    property color glassCard: root.materialActive ? root.solidSurface : (root.glassEnabled ? (glassManual ? glassControlFill(false) : glassFilm(0.085)) : surface)
    property color glassCardHover: root.materialActive ? root.solidSurface1 : (root.glassEnabled ? (glassManual ? glassControlFill(true) : glassFilm(0.16)) : surface1)
    property color glassIsland: root.materialActive ? root.solidSurface : (root.glassEnabled ? glassFilm(0.08) : bg)

    // On compact bars glyphs start close to the rim. Auto mode has an
    // independently contrast-tested center; manual mode intentionally
    // applies the requested clear pigment and keeps palette ink.
    readonly property real glassBarContrastCoverage: Math.min(1, Math.max(
        glassMinimumCoverage(bg, fg, fgMuted, 0.50), 0.79, 0.96*glassDensity))
    readonly property real glassBarCoverage: glassManual ? glassManualCoverage : glassBarContrastCoverage
    function barSurfaceTint(fallback) {
        if (!root.glassEnabled) return fallback
        return glassTint(bg, glassBarCoverage)
    }
    function barStatusInk(preferred) {
        if (root.glassEnabled) return glassSafeInk(preferred, bg, glassBarContrastCoverage)
        const tone = root.materialActive ? root.solidSurface : root.bg
        const light = luminance(tone) >= 0.18
        const pole = light ? 0 : 1
        const back = Qt.rgba(tone.r, tone.g, tone.b, 1)
        const level = luminance(back)
        for (let step = 0; step < 20; step++) {
            const amount = step / 20
            const ink = Qt.rgba(preferred.r * (1 - amount) + pole * amount,
                preferred.g * (1 - amount) + pole * amount, preferred.b * (1 - amount) + pole * amount, 1)
            const a = luminance(ink)
            if ((Math.max(a, level) + 0.05) / (Math.min(a, level) + 0.05) >= 4.65)
                return ink
        }
        return readableInk(preferred, back)
    }
    property color glassBorder: root.materialActive ? root.solidBorder : (root.glassEnabled ? root.glassLine(0.24) : "transparent")
    property color glassBorderStrong: root.materialActive ? root.solidBorderStrong : (root.glassEnabled ? root.glassLine(0.40) : surface1)
    property color glassHighlight: (root.glassEnabled ? root.glassSpec(0.55) : "transparent")
    property color glassHighlightSoft: (root.glassEnabled ? root.glassSpec(0.18) : "transparent")
    readonly property color glassEdge: root.materialActive ? root.solidBorder : (root.glassEnabled ? root.glassLine(0.32) : "transparent")
    readonly property color glassInnerGlow: (root.glassEnabled ? root.glassSpec(0.20) : "transparent")
    readonly property color glassPanelSoft: root.materialActive ? root.solidSurface : (root.glassEnabled ? glassFilm(0.06) : surface)
    property color chipFill: root.materialActive ? root.surface1 : (root.glassEnabled ? (glassManual ? glassControlFill(false) : glassFilm(0.075)) : root.surface)
    property color chipFillHover: root.materialActive ? root.tone(0.855, 0.235, 0.18) : (root.glassEnabled ? (glassManual ? glassControlFill(true) : glassFilm(0.14)) : root.surface1)

    Behavior on chipFill       { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on chipFillHover  { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }

    Behavior on bg       { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on surface  { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on surface1 { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on overlay  { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on fg       { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on fgMuted  { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on accent   { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on accent2  { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on green    { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on yellow   { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on orange   { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on red      { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on mauve    { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on pink     { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on teal     { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
    Behavior on sky      { ColorAnimation { duration: root.motionPalette; easing.type: Easing.InOutQuad } }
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
