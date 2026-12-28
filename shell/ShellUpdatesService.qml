pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    // Checks are read-only; only explicit, confirmed installation/rollback starts the detached worker.
    readonly property bool disabled: Quickshell.env("FENESTRA_NO_SHELL_UPDATE_CHECK") === "1"
    property bool checking: false
    property double lastCheck: 0    // last successful response, in milliseconds
    property double lastAttempt: 0
    property bool refreshWhenIdle: false
    property var snapshot: ({})
    property string errorCode: ""
    property var updateInfo: ({})
    property string pendingOperation: ""
    property double launchDeadline: 0
    property bool updateWorkerError: false
    readonly property bool updating: pendingOperation !== "" || updateInfo.busy === true
    readonly property bool captureIdle: !ScreenshotService.recording && !ScreenshotService.finalizing && !ScreenshotService.busy
    readonly property string localRevision: updateInfo.revision || ""
    readonly property bool canInstall: !disabled && !checking && !updating && captureIdle && hasUpdates && !dirty
        && updateInfo.available === true && updateInfo.phase !== "recovery-needed" && localRevision === installed && /^[0-9a-f]{40}$/.test(remote)
    readonly property bool canRollback: !disabled && !updating && captureIdle && updateInfo.rollbackAvailable === true
    readonly property string updateReason: {
        if (disabled) return ""
        if (!captureIdle) return I18n.t("Завершите запись или захват экрана перед обновлением.", "Finish recording or screenshot capture before updating.")
        switch (updateInfo.reason) {
        case "copy-only": return I18n.t("Встроенное обновление доступно только для обычной копии в ~/.config/quickshell. Связанный или нестандартный конфиг обновляйте через git.", "In-shell updates require a copied default config. Update linked or custom checkouts with git.")
        case "unknown": return I18n.t("Неизвестна установленная ревизия. Сначала обновите через install.sh.", "Unknown installed revision. Update with install.sh first.")
        case "tools": return I18n.t("Нужны git, Quickshell и GNU mv с атомарным обменом.", "Git, Quickshell and GNU mv with atomic exchange are required.")
        default: return ""
        }
    }
    readonly property string updateStateText: {
        if (updateWorkerError) return I18n.t("Не удалось запустить обновление.", "Could not start the update worker.")
        if (pendingOperation !== "" && updateInfo.operation !== pendingOperation) return I18n.t("Запуск обновления…", "Starting updater…")
        switch (updateInfo.phase) {
        case "fetching": return I18n.t("Загрузка подтверждённой версии master…", "Fetching the confirmed master revision…")
        case "staging": return I18n.t("Проверка файлов и подготовка копии…", "Checking files and staging the new copy…")
        case "stopping": return I18n.t("Сохранение настроек и остановка оболочки…", "Preserving settings and stopping shell…")
        case "starting": return I18n.t("Запуск и проверка новой оболочки…", "Starting and checking the new shell…")
        case "restoring": return I18n.t("Восстановление предыдущей копии…", "Restoring previous installation…")
        case "done": return I18n.t("Fenestra обновлена. Резервная копия сохранена.", "Fenestra updated. Recovery copy retained.")
        case "rolled-back": return I18n.t("Новая оболочка не запустилась. Предыдущая версия восстановлена.", "New shell failed to start. Previous version restored.")
        case "rollback-done": return I18n.t("Предыдущая версия восстановлена.", "Previous version restored.")
        case "interrupted": return I18n.t("Обновление прервано. Проверьте текущую версию и резервную копию.", "Update interrupted. Check the current version and recovery copy.")
        case "recovery-needed": return I18n.t("Не удалось завершить восстановление. Используйте инструкцию отката.", "Recovery could not finish. Use the rollback instructions.")
        case "failed": return I18n.t("Обновление не завершено. Текущая установка сохранена.", "Update did not finish. Current installation preserved.")
        default: return ""
        }
    }
    readonly property string updateErrorText: {
        switch (updateInfo.error) {
        case "stale": return I18n.t("Версия изменилась. Выполните проверку снова.", "Revision changed. Check again.")
        case "local-changes": return I18n.t("В файлах оболочки есть локальные изменения. Автоматическая замена отменена.", "Local shell code has changed. Automatic replacement cancelled.")
        case "busy-shell": return I18n.t("Оболочка блокируется или выполняет захват экрана. Повторите позже.", "The shell is locked or capturing the screen. Try again later.")
        case "history": return I18n.t("Установленная версия не является предком master.", "Installed revision is not an ancestor of master.")
        case "instances": return I18n.t("Не удалось однозначно определить экземпляр Quickshell.", "Could not uniquely identify the Quickshell instance.")
        case "settings-conflict": return I18n.t("Конфликт файлов настроек. Установка отменена.", "Settings file conflict. Installation cancelled.")
        case "archive": return I18n.t("Новая копия не прошла проверку.", "New snapshot failed validation.")
        case "start": return I18n.t("Новая оболочка не ответила на IPC.", "The new shell did not respond to IPC.")
        case "operation": return I18n.t("Не удалось завершить операцию. Проверьте сеть и свободное место.", "Operation failed. Check network and available disk space.")
        default: return ""
        }
    }
    readonly property string status: disabled ? "disabled" : errorCode ? "error" : snapshot.status || "idle"
    readonly property string installed: snapshot.installed || ""
    readonly property string remote: snapshot.remote || ""
    readonly property string latestRelease: snapshot.release_tag || ""
    readonly property bool releaseChecked: snapshot.release_checked === true
    readonly property string installedVersion: snapshot.installed_release
        || (snapshot.installed_base ? snapshot.installed_base + " · " + I18n.t("сборка", "build") : "")
    readonly property string availableVersion: snapshot.remote_release || (remote ? I18n.t("сборка", "build") : "")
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
        case "behind": return I18n.t("Доступно новых коммитов: ", "New commits available: ") + count
        case "current": return dirty ? I18n.t("Актуальная ревизия с локальными изменениями", "Current revision with local changes")
                                     : I18n.t("Установлена актуальная ревизия", "Installed revision is current")
        case "ahead": return I18n.t("Установленная сборка новее доступной", "Installed build is ahead of the available revision")
        case "diverged": return I18n.t("Истории установленной версии и master разошлись", "Installed revision and master have diverged")
        case "unknown": return I18n.t("Ревизия установленной копии неизвестна", "Installed revision is unknown")
        case "unrelated": return I18n.t("GitHub не может сопоставить эту ревизию с master", "GitHub could not compare this revision with master")
        case "error": return I18n.t("Не удалось проверить Fenestra", "Could not check Fenestra")
        case "disabled": return I18n.t("Проверка Fenestra отключена", "Fenestra checks are disabled")
        default: return I18n.t("Fenestra ещё не проверялась", "Fenestra has not been checked yet")
        }
    }

    function ensureFresh() {
        refreshUpdaterState()
        if (!lastAttempt || Date.now() - lastAttempt >= (errorCode ? 60000 : 15 * 60000)) refresh()
    }

    // A replacement process has no pendingOperation of its own. If the worker
    // reopens this page before releasing its lock, replay its read-only check.
    function resumeDeferredCheck() {
        if (refreshWhenIdle && !updating && !checking && !probe.running) refresh()
    }
    onUpdatingChanged: if (!updating && refreshWhenIdle) Qt.callLater(root.resumeDeferredCheck)

    function refresh() {
        if (disabled) return
        if (updating) { refreshWhenIdle = true; return }
        if (checking || probe.running) return
        refreshWhenIdle = false
        checking = true
        lastAttempt = Date.now()
        probe.running = true
    }

    readonly property string updater: decodeURIComponent(String(Qt.resolvedUrl("tools/in_shell_update.py")).replace(/^file:\/\//, ""))
    function refreshUpdaterState() {
        if (!disabled && !updateProbe.running) updateProbe.running = true
    }
    function startUpdate(expected, requested) {
        if (!canInstall || expected !== installed || requested !== remote) return
        launchWorker(["apply", expected, requested])
    }
    function startRollback(expected) {
        if (!canRollback || expected !== localRevision) return
        launchWorker(["rollback", expected])
    }
    function launchWorker(args) {
        if (updating || disabled) return
        pendingOperation = String(Date.now())
        launchDeadline = Date.now() + 10000
        updateWorkerError = false
        Quickshell.execDetached(["/usr/bin/env", "python3", "-B", updater, args[0], pendingOperation].concat(args.slice(1)))
        refreshUpdaterState()
    }
    readonly property Timer updateTimer: Timer {
        interval: 600
        running: root.updating && !root.disabled
        repeat: true
        onTriggered: root.refreshUpdaterState()
    }
    readonly property Process updateProbe: Process {
        command: ["/usr/bin/env", "python3", "-B", root.updater, "status"]
        stdout: StdioCollector { id: updateOutput }
        onExited: (code, exitStatus) => {
            try {
                if (code !== 0 || exitStatus !== 0) throw new Error("probe")
                const next = JSON.parse(updateOutput.text)
                root.updateInfo = next
                if (next.importRecovery && !importRecovery.running) importRecovery.running = true
                if (root.pendingOperation && next.operation === root.pendingOperation) {
                    if (!next.busy && ["done", "failed", "rolled-back", "rollback-done", "interrupted", "recovery-needed"].includes(next.phase)) {
                        root.pendingOperation = ""
                        root.refresh()
                    }
                } else if (root.pendingOperation && Date.now() >= root.launchDeadline) {
                    root.pendingOperation = ""; root.updateWorkerError = true
                }
            } catch (_) {
                if (root.pendingOperation && Date.now() >= root.launchDeadline) {
                    root.pendingOperation = ""; root.updateWorkerError = true
                }
            }
        }
    }
    readonly property Process importRecovery: Process {
        command: ["/usr/bin/env", "python3", "-B", root.updater, "recover-imports"]
        onExited: (code, status) => {
            if (code || status) DesktopFeedback.report("error", I18n.t("Копии настроек остались в каталоге отката", "Settings snapshots remain in the rollback folder"))
        }
    }
    Component.onCompleted: refreshUpdaterState()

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
                if (root.refreshWhenIdle) Qt.callLater(root.resumeDeferredCheck)
            }
        }
    }
}
