pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    // No startup polling, auth token, package-manager calls or installation side effects.
    readonly property bool disabled: Quickshell.env("FENESTRA_NO_SHELL_UPDATE_CHECK") === "1"
    property bool checking: false
    property double lastCheck: 0    // last successful response, in milliseconds
    property double lastAttempt: 0
    property var snapshot: ({})
    property string errorCode: ""
    readonly property string status: disabled ? "disabled" : errorCode ? "error" : snapshot.status || "idle"
    readonly property string installed: snapshot.installed || ""
    readonly property string remote: snapshot.remote || ""
    readonly property bool dirty: snapshot.dirty === true
    readonly property int count: snapshot.count || 0
    readonly property bool hasUpdates: status === "behind" && count > 0
    readonly property var commits: snapshot.commits || []
    readonly property string errorText: {
        switch (errorCode) {
        case "": return ""
        case "network": return I18n.t("Не удалось связаться с GitHub. Проверьте подключение.", "Could not reach GitHub. Check your connection.")
        case "rate-limit": return I18n.t("Достигнут лимит запросов GitHub. Попробуйте позже.", "GitHub’s request limit was reached. Try again later.")
        case "github": return I18n.t("GitHub не предоставил данные репозитория.", "GitHub could not provide repository data.")
        case "response": return I18n.t("Не удалось прочитать ответ GitHub.", "Could not read the GitHub response.")
        case "size": return I18n.t("Сравнение слишком велико. Откройте историю на GitHub.", "Comparison too large. Open the history on GitHub.")
        default: return I18n.t("Не удалось запустить проверку. Нужен Python 3.", "Could not run the checker. Python 3 is required.")
        }
    }
    readonly property string statusText: {
        if (checking) return I18n.t("Проверка GitHub…", "Checking GitHub…")
        switch (status) {
        case "behind": return I18n.t("Новые коммиты в master: ", "New commits on master: ") + count
        case "current": return dirty ? I18n.t("Ревизия master с локальными изменениями", "Master revision with local changes")
                                     : I18n.t("Установлена текущая ревизия master", "Installed revision matches master")
        case "ahead": return I18n.t("Установленная версия опережает master", "Installed revision is ahead of master")
        case "diverged": return I18n.t("Истории установленной версии и master разошлись", "Installed revision and master have diverged")
        case "unknown": return I18n.t("Ревизия установленной копии неизвестна", "Installed revision is unknown")
        case "unrelated": return I18n.t("GitHub не может сопоставить эту ревизию с master", "GitHub could not compare this revision with master")
        case "error": return I18n.t("Не удалось проверить Fenestra", "Could not check Fenestra")
        case "disabled": return I18n.t("Проверка Fenestra отключена", "Fenestra checks are disabled")
        default: return I18n.t("Fenestra ещё не проверялась", "Fenestra has not been checked yet")
        }
    }

    function ensureFresh() {
        if (!lastAttempt || Date.now() - lastAttempt >= (errorCode ? 60000 : 15 * 60000)) refresh()
    }

    function refresh() {
        if (disabled || checking || probe.running) return
        checking = true
        lastAttempt = Date.now()
        probe.running = true
    }

    // Resolve beside the loaded QML, even for custom -p paths, symlinks or spaces.
    readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("tools/shell_updates.py")).replace(/^file:\/\//, ""))
    readonly property Process probe: Process {
        command: ["/usr/bin/env", "python3", "-B", root.helper]
        stdout: StdioCollector { id: output }
        onExited: (code, exitStatus) => {
            try {
                if (code !== 0 || exitStatus !== 0) throw new Error("helper")
                const next = JSON.parse(output.text)
                if (next.status === "error") {
                    // Show cached results only when they were read for this same revision.
                    if (!root.lastCheck || next.installed !== root.installed || next.dirty !== root.dirty) {
                        root.snapshot = next
                        root.lastCheck = 0
                    }
                    root.errorCode = next.error || "helper"
                } else {
                    root.snapshot = next
                    root.errorCode = ""
                    root.lastCheck = Date.now()
                }
            } catch (_) {
                root.errorCode = "helper"
            } finally {
                root.checking = false
            }
        }
    }
}
