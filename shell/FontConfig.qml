pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    width: 0
    height: 0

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
    property string family: defaultFamily

    // Глобальный масштаб шрифта (множитель ко всем font.pixelSize).
    readonly property real minScale: 0.8
    readonly property real maxScale: 1.5
    readonly property var scalePresets: [0.9, 1.0, 1.1, 1.25]
    property real scale: 1.0

    function clampScale(v) {
        var s = Number(v)
        if (isNaN(s)) return 1.0
        return Math.max(minScale, Math.min(maxScale, s))
    }

    function isValidFamily(f) {
        for (var i = 0; i < availableFonts.length; i++)
            if (availableFonts[i].family === f) return true
        return false
    }

    function metaFor(f) {
        for (var i = 0; i < availableFonts.length; i++)
            if (availableFonts[i].family === f) return availableFonts[i]
        return null
    }

    function setFamily(f) {
        if (isValidFamily(f)) { root.family = f; save() }
    }

    function setScale(v) {
        var s = clampScale(v)
        if (s !== root.scale) { root.scale = s; save() }
    }

    function reset() {
        root.family = defaultFamily
        root.scale = 1.0
        save()
    }

    readonly property string repoDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")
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
            var obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false
            if (obj.family !== undefined) {
                if (root.isValidFamily(obj.family)) root.family = obj.family
                else root._configSanitized = true
            }
            if (obj.scale !== undefined) {
                var s = Number(obj.scale)
                if (!isNaN(s) && s >= root.minScale && s <= root.maxScale) root.scale = s
                else root._configSanitized = true
            }
            if (fromDefault) {
                root._loadedFromDefault = true
                if (root.family !== root.defaultFamily) root.save()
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
        path: root.configPath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            var txt = cfgFile.text()
            if (!root.applyConfigText(txt, false)) {
                ConfigGuard.reportBroken("font-config.json", txt)
                root.family = root.defaultFamily
            } else if (root._configSanitized) {
                ConfigGuard.reportSanitized("font-config.json")
            }
        }

        onLoadFailed: function(error) {
            root.family = root.defaultFamily
        }

        onFileChanged: cfgFile.reload()
    }

    Process {
        id: saveProc
        command: ["bash", "-c", "true"]
        running: false
    }

    function save() {
        try {
            var obj = { configVersion: root.configVersion, family: root.family, scale: root.scale }
            var json = JSON.stringify(obj).replace(/'/g, "'\\''")
            var dir = root.configDir.replace(/'/g, "'\\''")
            var path = root.configPath.replace(/'/g, "'\\''")
            saveProc.command = ["bash", "-lc", "mkdir -p '" + dir + "' && printf '%s' '" + json + "' > '" + path + "'"]
            saveProc.running = true
        } catch (e) {
        }
    }
}
