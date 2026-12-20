pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Страховка конфигов при старте: если файл не удалось разобрать, его исходное
// содержимое сохраняется рядом как <имя>.bak, а сервис откатывается на
// дефолты. Все находки за сессию показываются одним уведомлением.
Item {
    id: root
    visible: false
    width: 0
    height: 0

    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string configDir: configHome + "/quickshell"

    property var _queue: []
    property var _broken: []
    property var _fixed: []
    property bool _notified: false

    function quote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
    }

    function reportBroken(name, rawText) {
        var text = (rawText === undefined || rawText === null) ? "" : String(rawText)
        if (text.trim() === "") return
        if (root._broken.indexOf(name) === -1) root._broken.push(name)
        root._queue.push({ name: name, text: text })
        root._runBackups()
        notifyTimer.restart()
    }

    function reportSanitized(name) {
        if (root._fixed.indexOf(name) === -1) root._fixed.push(name)
        notifyTimer.restart()
    }

    function _runBackups() {
        if (backupProc.running) return
        var item = root._queue.shift()
        if (!item) return
        var path = root.configDir + "/" + item.name + ".bak"
        backupProc.command = ["bash", "-c", "printf '%s' " + root.quote(item.text) + " > " + root.quote(path)]
        backupProc.running = true
    }

    Process {
        id: backupProc
        running: false
        onExited: (code, status) => root._runBackups()
    }

    Timer {
        id: notifyTimer
        interval: 1500
        repeat: false
        onTriggered: root._notify()
    }

    function _notify() {
        if (root._notified) return
        if (root._broken.length === 0 && root._fixed.length === 0) return
        root._notified = true
        var parts = []
        if (root._broken.length > 0)
            parts.push(I18n.t("Сохранены как .bak: ", "Saved as .bak: ") + root._broken.join(", "))
        if (root._fixed.length > 0)
            parts.push(I18n.t("Исправлены недопустимые значения: ", "Invalid values corrected: ") + root._fixed.join(", "))
        NotificationService.addNotification({
            appName: I18n.t("Настройки", "Settings"),
            summary: I18n.t("Настройки проверены", "Settings checked"),
            body: parts.join(" · "),
            urgency: 1
        })
    }
}
