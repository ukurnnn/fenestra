pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    // Manifest files never enter the QML import path. Only the trusted broker
    // starts here, with a fixed argv shape and no shell interpreter.
    readonly property bool disabled: Quickshell.env("FENESTRA_NO_EXTENSIONS") === "1"
    readonly property string directoryLabel: {
        const base = Quickshell.env("XDG_CONFIG_HOME") || ""
        return (base.startsWith("/") ? base : Quickshell.env("HOME") + "/.config") + "/fenestra/extensions"
    }
    readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("tools/extensions.py")).replace(/^file:\/\//, ""))
    property bool busy: false
    property bool loaded: false
    property double lastCheck: 0
    property var entries: []
    property var warnings: []
    property string error: ""
    readonly property var launcherAliases: {
        const result = []
        for (const entry of entries) {
            if (entry.enabled === true && !entry.error)
                for (const alias of entry.aliases) result.push(alias)
        }
        return result
    }

    // Only IDs (never executable strings or paths) may reach the caller.
    function pageForAlias(aliasId) {
        const found = launcherAliases.find(alias => alias.id === aliasId)
        return found ? found.page : ""
    }
    function ensureLoaded() {
        // No idle polling. This is called as a surface opens, not on every keystroke.
        if (!loaded || Date.now() - lastCheck > 5000) refresh()
    }
    function refresh() { request(["list"]) }
    function setEnabled(ident, digest, on) {
        const entry = entries.find(e => e.id === ident && e.digest === digest && !e.error)
        if (!entry || entry.enabled === on) return
        request(on ? ["enable", entry.id, entry.digest] : ["disable", entry.id])
    }
    function request(args) {
        if (disabled || busy || probe.running) return
        busy = true
        probe.command = ["/usr/bin/env", "python3", "-I", "-B", "-S", helper].concat(args)
        probe.running = true
        watchdog.restart()
    }
    function message(code) {
        switch (code) {
        case "": return ""
        case "file": return I18n.t("Нужен обычный файл, не ссылка.", "Use a regular file, not a link.")
        case "size": return I18n.t("Файл слишком большой (максимум 16 КиБ).", "File exceeds the 16 KiB limit.")
        case "json": return I18n.t("Некорректный JSON или повтор ключа.", "Invalid JSON or duplicate key.")
        case "schema": return I18n.t("Неизвестные или отсутствующие поля.", "Unknown or missing fields.")
        case "version": return I18n.t("Нужен apiVersion: 1.", "Requires apiVersion: 1.")
        case "id": return I18n.t("ID должен совпадать с именем файла.", "ID must match the filename.")
        case "namespace": return I18n.t("Префикс fenestra. зарезервирован.", "The fenestra. prefix is reserved.")
        case "capability": return I18n.t("Неподдерживаемое разрешение.", "Unsupported capability.")
        case "page": return I18n.t("Такой переход не разрешён.", "Page destination is not allowed.")
        case "aliases": return I18n.t("Некорректные или повторяющиеся ярлыки.", "Invalid or duplicate shortcuts.")
        case "text": return I18n.t("Проверьте длину и формат текста.", "Check text length and formatting.")
        case "changed": return I18n.t("Файл изменился. Проверьте его снова.", "File changed. Review it again.")
        case "directory-limit": return I18n.t("Папка пропущена: максимум 32 манифеста и 128 файлов.", "Folder skipped: limit of 32 manifests and 128 entries.")
        case "directory": return I18n.t("Не удалось открыть папку расширений.", "Cannot open the extensions folder.")
        case "state": return I18n.t("Нет доступа к сохранённым разрешениям.", "Cannot access saved permissions.")
        default: return I18n.t("Не удалось запустить проверку расширений.", "Extension broker failed.")
        }
    }

    readonly property Timer watchdog: Timer {
        interval: 5000
        onTriggered: if (root.probe.running) root.probe.signal(9)
    }
    readonly property Process probe: Process {
        stdout: StdioCollector { id: output }
        onExited: (code, status) => {
            root.watchdog.stop()
            try {
                if (code !== 0 || status !== 0) throw new Error("broker")
                const next = JSON.parse(output.text)
                if (next.apiVersion !== 1 || !Array.isArray(next.entries) || !Array.isArray(next.warnings))
                    throw new Error("broker")
                root.entries = next.entries
                root.warnings = next.warnings
                root.error = next.error
            } catch (_) {
                // A failed worker (including timeout/crash) cannot leave stale aliases live.
                root.entries = []
                root.warnings = []
                root.error = "broker"
            }
            root.lastCheck = Date.now()
            root.loaded = true
            root.busy = false
        }
    }
}
