pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    // Курируемый список установленных Nerd Font-семейств. Патченные под
    // иконки шрифты, поэтому глифы бара/меню (󰕾 󰖩 …) рисуются корректно.
    readonly property var availableFonts: [
        { id: "jetbrains", family: "JetBrainsMono Nerd Font", label: "JetBrains Mono",  note: I18n.t("По умолчанию", "Default") },
        { id: "firacode",  family: "FiraCode Nerd Font",      label: "Fira Code",       note: I18n.t("Лигатуры", "Ligatures") },
        { id: "hack",      family: "Hack Nerd Font",          label: "Hack",            note: I18n.t("Строгий", "Clean") },
        { id: "cascadia",  family: "CaskaydiaCove Nerd Font", label: "Cascadia Code",   note: I18n.t("Мягкие концы", "Soft corners") },
        { id: "sauce",     family: "SauceCodePro Nerd Font",  label: "Source Code Pro", note: I18n.t("Нейтральный", "Neutral") },
        { id: "meslo",     family: "MesloLGS Nerd Font",      label: "MesloLGS",        note: I18n.t("Терминальный", "Terminal") }
    ]

    readonly property string defaultFamily: "JetBrainsMono Nerd Font"

    // Активное семейство шрифта всего интерфейса.
    property string savedFamily: defaultFamily
    readonly property string family: Theme.studioDraft?.font || root.savedFamily

    // Глобальный масштаб шрифта (множитель ко всем font.pixelSize).
    readonly property real minScale: 0.8
    readonly property real maxScale: 1.5
    readonly property var scalePresets: [0.9, 1.0, 1.1, 1.25]
    property real savedScale: 1.0
    readonly property real scale: Theme.studioDraft?.fontScale ?? root.savedScale

    function clampScale(v) {
        var s = Number(v)
        if (isNaN(s)) return 1.0
        return Math.max(minScale, Math.min(maxScale, s))
    }

    function isValidFamily(f) {
        for (let i = 0; i < availableFonts.length; i++)
            if (availableFonts[i].family === f) return true
        return false
    }

    function metaFor(f) {
        for (let i = 0; i < availableFonts.length; i++)
            if (availableFonts[i].family === f) return availableFonts[i]
        return null
    }

    function setFamily(f) {
        if (isValidFamily(f)) { root.savedFamily = f; save() }
    }

    function setScale(v) {
        var s = clampScale(v)
        if (s !== root.savedScale) { root.savedScale = s; save() }
    }

    // The existing Fonts slider persists on release, not on every move.
    function setScaleDuringDrag(v) { root.savedScale = clampScale(v) }

    function setAppearance(f, scale) {
        const nextFamily = root.isValidFamily(f) ? f : root.savedFamily
        const nextScale = scale === null || scale === undefined ? root.savedScale : clampScale(scale)
        if (nextFamily === root.savedFamily && nextScale === root.savedScale) return
        root.savedFamily = nextFamily
        root.savedScale = nextScale
        root.save()
    }

    function reset() {
        root.savedFamily = defaultFamily
        root.savedScale = 1.0
        save()
    }

    readonly property string repoDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, ""))
    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string configDir: configHome + "/quickshell"
    readonly property string configPath: configDir + "/font-config.json"
    readonly property int configVersion: 1

    property bool _loadedFromDefault: false
    property bool _configSanitized: false

    function applyConfigText(txt, fromDefault) {
        var text = (txt || "").trim()
        if (text === "") return false
        root._configSanitized = false
        try {
            let obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false
            if (obj.family !== undefined) {
                if (root.isValidFamily(obj.family)) root.savedFamily = obj.family
                else root._configSanitized = true
            }
            if (obj.scale !== undefined) {
                let s = Number(obj.scale)
                if (!isNaN(s) && s >= root.minScale && s <= root.maxScale) root.savedScale = s
                else root._configSanitized = true
            }
            if (fromDefault) {
                root._loadedFromDefault = true
                if (root.savedFamily !== root.defaultFamily) root.save()
            } else if (root._configSanitized) {
                root.save()
            }
            return true
        } catch (e) {
            return false
        }
    }

    FileView {
        id: cfgFile
        atomicWrites: true
        onSaveFailed: error => console.warn("Cannot save font-config.json", error)
        path: root.configPath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            var txt = cfgFile.text()
            if (!root.applyConfigText(txt, false)) {
                ConfigGuard.reportBroken("font-config.json", txt)
                root.savedFamily = root.defaultFamily
            } else if (root._configSanitized) {
                ConfigGuard.reportSanitized("font-config.json")
            }
        }

        onLoadFailed: function(error) {
            ensureDir.running = true
            root.savedFamily = root.defaultFamily
        }

        onFileChanged: cfgFile.reload()
    }

    Process {
        id: ensureDir
        command: ["mkdir", "-p", root.configDir]
    }

    function save() {
        const obj = { configVersion: root.configVersion, family: root.savedFamily, scale: root.savedScale }
        cfgFile.setText(JSON.stringify(obj, null, 2) + "\n")
    }
}
