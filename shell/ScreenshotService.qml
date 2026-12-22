pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    width: 0
    height: 0

    // Куда сохранять снимки и записи. Пути можно задавать как абсолютные,
    // так и от домашнего каталога (~/...). Пустое/битое значение сбрасывается
    // на дефолт при загрузке конфига.
    property string directory: "~/Pictures/Screenshots"
    property string recordingDirectory: "~/Videos/Screenrecords"
    property bool showNotification: true
    property bool busy: false
    property bool recording: false
    property string recordingPath: ""
    // Only the most recent successful result, in memory for this shell session.
    property string lastPath: ""
    property string lastKind: ""
    property string lastPreview: ""
    property string lastMode: ""
    property string _lastIdentity: ""
    property int lastPixelWidth: 0
    property int lastPixelHeight: 0
    property bool lastAvailable: false
    // A clipboard/viewer completing late must not replace feedback for a newer attempt.
    property int _statusSerial: 0
    property bool finalizing: false
    property bool _forceStopped: false
    readonly property bool stopping: root._stopRequested
    readonly property bool copying: clipboardProc.running
    readonly property string captureHelper: decodeURIComponent(String(Qt.resolvedUrl("tools/capture.py")).replace(/^file:\/\//, ""))
    property var _feedback: null
    readonly property string message: _feedback ? I18n.t(_feedback[0], _feedback[1]) + _feedback[2] : ""
    function feedback(ru, en, detail) { root._feedback = [ru, en, detail || ""] }
    property bool _stopRequested: false
    property bool _configSanitized: false
    property double _niriNotifyUntil: 0
    property string _niriExpectedPath: ""

    readonly property string repoDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, ""))
    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string configDir: configHome + "/quickshell"
    readonly property string configPath: configDir + "/screenshot-config.json"
    readonly property string defaultConfigPath: repoDir + "/screenshot-config.default.json"
    readonly property int configVersion: 1

    function validDirectory(p) {
        if (typeof p !== "string") return false
        p = p.trim()
        if (p === "" || /[\r\n\0]/.test(p)) return false
        return p.charAt(0) === "/" || p === "~" || p.indexOf("~/") === 0
    }

    function normalizeDirectory(p) {
        p = String(p || "").trim()
        while (p.length > 1 && p.charAt(p.length - 1) === "/" && p !== "~")
            p = p.slice(0, -1)
        return p
    }

    function expandDirectory(p) {
        p = normalizeDirectory(p)
        var home = Quickshell.env("HOME") || ""
        if (p === "~") return home
        if (p.indexOf("~/") === 0) return home + p.substring(1)
        return p
    }

    function pad2(n) {
        return n < 10 ? "0" + n : String(n)
    }

    function pad3(n) {
        if (n < 10) return "00" + n
        if (n < 100) return "0" + n
        return String(n)
    }

    function stamp() {
        var d = new Date()
        return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate())
            + "_" + pad2(d.getHours()) + "-" + pad2(d.getMinutes()) + "-" + pad2(d.getSeconds())
            + "-" + pad3(d.getMilliseconds())
    }

    function makePath(dir, prefix, ext) {
        return expandDirectory(dir) + "/" + prefix + "_" + stamp() + ext
    }

    function fileUrl(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/")
    }

    function resultCommand(action, kind, path, identity) {
        const cmd = ["python3", root.captureHelper, action + "-" + kind, path]
        if (identity) cmd.push(identity)
        return cmd
    }

    function openLast() {
        return openResult(root.lastKind, root.lastPath, root._lastIdentity)
    }

    function openResult(kind, path, identity) {
        if (!path || openProc.running || (kind !== "image" && kind !== "video")) return false
        openProc.target = path
        openProc.serial = ++root._statusSerial
        openProc.command = root.resultCommand("open", kind, path, identity)
        openProc.running = true
        return true
    }

    function checkLast() {
        // Only when the page is opened; no background watcher or content scan.
        if (!root.lastPath || !root.lastAvailable || probeProc.running) return
        probeProc.target = root.lastPath
        probeProc.command = root.resultCommand("check", root.lastKind, root.lastPath, root._lastIdentity)
        probeProc.running = true
    }

    Process {
        id: probeProc
        property string target: ""
        onExited: (code, status) => {
            if (code === 3 && status === 0 && target === root.lastPath) root.unavailable(target)
        }
    }

    function unavailable(path) {
        if (root.lastPath === path) {
            root.lastAvailable = false
            root.lastPreview = ""
        }
        root.feedback("Сохранённый файл недоступен или изменился.", "The saved file is unavailable or has changed.")
    }

    Process {
        id: openProc
        property int serial: 0
        property string target: ""
        onExited: (code, status) => {
            if (serial !== root._statusSerial) return
            if (code === 3 && status === 0) root.unavailable(target)
            else if (code !== 0 || status !== 0)
                root.feedback("Не удалось открыть файл. Проверьте приложение по умолчанию.", "Could not open the file. Check your default application.")
        }
    }

    function copyLast() {
        return copyResult(root.lastKind, root.lastPath, true, root._lastIdentity)
    }

    function makeScreenshotPath() {
        return makePath(root.directory, "Screenshot", ".png")
    }

    function makeRecordingPath() {
        return makePath(root.recordingDirectory, "Recording", ".mp4")
    }

    function setDirectory(v) {
        ++root._statusSerial
        var p = normalizeDirectory(v)
        if (!validDirectory(p)) {
            root.feedback("Путь должен быть абсолютным или начинаться с ~/", "Path must be absolute or start with ~/")
            return false
        }
        root.directory = p
        root.feedback("Сохранено", "Saved")
        root.save()
        return true
    }

    function setRecordingDirectory(v) {
        ++root._statusSerial
        var p = normalizeDirectory(v)
        if (!validDirectory(p)) {
            root.feedback("Путь должен быть абсолютным или начинаться с ~/", "Path must be absolute or start with ~/")
            return false
        }
        root.recordingDirectory = p
        root.feedback("Сохранено", "Saved")
        root.save()
        return true
    }

    function applyConfigText(txt, fromDefault) {
        var text = (txt || "").trim()
        if (text === "") return false
        root._configSanitized = false
        try {
            let obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false

            let v = obj.configVersion !== undefined ? parseInt(obj.configVersion) : 1
            if (isNaN(v) || v < 1) {
                v = 1
                root._configSanitized = true
            }

            if (validDirectory(obj.directory)) {
                root.directory = normalizeDirectory(obj.directory)
            } else if (obj.directory !== undefined) {
                root._configSanitized = true
            }
            if (validDirectory(obj.recordingDirectory)) {
                root.recordingDirectory = normalizeDirectory(obj.recordingDirectory)
            } else if (obj.recordingDirectory !== undefined) {
                root._configSanitized = true
            }
            if (typeof obj.showNotification === "boolean") {
                root.showNotification = obj.showNotification
            } else if (obj.showNotification !== undefined) {
                root._configSanitized = true
            }

            if (!validDirectory(root.directory)) {
                root.directory = "~/Pictures/Screenshots"
                root._configSanitized = true
            }
            if (!validDirectory(root.recordingDirectory)) {
                root.recordingDirectory = "~/Videos/Screenrecords"
                root._configSanitized = true
            }

            if (fromDefault || v < root.configVersion || root._configSanitized)
                root.save()
            return true
        } catch (e) {
            return false
        }
    }

    function loadDefaults() {
        if (defaultCfgFile.preload) defaultCfgFile.reload()
        else defaultCfgFile.preload = true
    }

    FileView {
        id: cfgFile
        path: root.configPath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            var txt = cfgFile.text().trim()
            if (root._writtenJson !== "" && txt === root._writtenJson) return
            if (!root.applyConfigText(txt, false)) {
                ConfigGuard.reportBroken("screenshot-config.json", txt)
                root.loadDefaults()
            } else if (root._configSanitized) {
                ConfigGuard.reportSanitized("screenshot-config.json")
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
        onLoaded: { root.applyConfigText(defaultCfgFile.text(), true) }
    }

    property bool _saveDirty: false
    property string _writtenJson: ""

    Process {
        id: saveProc
        command: ["bash", "-c", "true"]
        running: false
        onRunningChanged: {
            if (running) return
            if (root._saveDirty) root._writeConfig()
        }
    }

    function save() {
        if (saveProc.running) {
            root._saveDirty = true
            return
        }
        root._writeConfig()
    }

    function _writeConfig() {
        try {
            root._saveDirty = false
            let obj = {
                configVersion: root.configVersion,
                directory: root.directory,
                recordingDirectory: root.recordingDirectory,
                showNotification: root.showNotification
            }
            let json = JSON.stringify(obj)
            root._writtenJson = json
            let q = json.replace(/'/g, "'\\''")
            let dir = root.configDir.replace(/'/g, "'\\''")
            let path = root.configPath.replace(/'/g, "'\\''")
            saveProc.command = ["bash", "-lc", "mkdir -p '" + dir + "' && printf '%s' '" + q + "' > '" + path + "'"]
            saveProc.running = true
        } catch (e) {
        }
    }

    function notifyShot(path, identity) {
        if (!root.showNotification) return
        var openAction = {
            identifier: "open",
            text: I18n.t("Открыть", "Open"),
            invoke: function() { root.openResult("image", path, identity) }
        }
        NotificationService.addNotification({
            appName: I18n.t("Скриншоты", "Screenshots"),
            summary: I18n.t("Скриншот сохранён", "Screenshot saved"),
            body: path,
            image: root.fileUrl(path),
            preview: true,
            urgency: 1,
            actions: [openAction, {identifier: "copy", text: I18n.t("Копировать", "Copy"),
                invoke: function() { root.copyResult("image", path, true, identity) }}]
        })
    }

    function notifyRecordingSaved(path, identity) {
        if (!root.showNotification) return
        var openAction = {
            identifier: "open",
            text: I18n.t("Открыть", "Open"),
            invoke: function() { root.openResult("video", path, identity) }
        }
        NotificationService.addNotification({
            appName: I18n.t("Запись экрана", "Screen recording"),
            summary: I18n.t("Запись сохранена", "Recording saved"),
            body: path,
            urgency: 1,
            actions: [openAction, {identifier: "copy", text: I18n.t("Копировать файл", "Copy file"),
                invoke: function() { root.copyResult("video", path, true, identity) }}]
        })
    }

    function notifyError(ru, en, detail) {
        ++root._statusSerial
        root.feedback(ru, en, detail)
        NotificationService.addNotification({
            appName: I18n.t("Скриншоты", "Screenshots"),
            summary: I18n.t("Не удалось выполнить действие", "Action failed"),
            body: root.message,
            urgency: 1
        })
    }

    Process {
        id: captureProc
        property string kind: ""
        property string target: ""
        stdout: StdioCollector { id: captureOutput }
        onExited: (code, status) => {
            const path = target
            target = ""
            root.busy = false
            if (code === 0 && status === 0) {
                let size = {}
                try { size = JSON.parse(captureOutput.text) } catch (e) {}
                root.setResult("image", path, root.fileUrl(path), kind, size.width, size.height, size.identity)
                // Niri also sets the selection itself. wl-copy remains optional.
                if (!Dependencies.ready || Dependencies.has("wl-copy")) root.copyResult("image", path, false, size.identity)
                root.notifyShot(path, size.identity)
            } else if (code === 2 && status === 0) {
                root.captureCancelled()
            } else {
                if (code === 6) root.notifyError("Не удалось определить окно или экран для захвата. Рабочий стол не снят.", "No capture target was available. The desktop was not captured.")
                else if (code === 127) root.notifyError("Не найден инструмент захвата для этой сессии.", "A capture tool required by this session is missing.")
                else if (captureProc.kind === "window" && CompositorService.compositorId === "hyprland")
                    root.notifyError("Снимок окна не сохранён. Проверьте папку и поддержку grim -T.", "Window capture was not saved. Check the folder and support for grim -T.")
                else root.notifyError("Снимок не сохранён. Проверьте выбранный экран и папку.", "Screenshot not saved. Check the selected screen and folder.")
            }
        }
    }

    function captureCancelled() {
        ++root._statusSerial
        root.feedback("Захват отменён. Новый файл не создан.", "Capture cancelled. No new file was created.")
    }

    function setResult(kind, path, preview, mode, pixelWidth, pixelHeight, identity) {
        ++root._statusSerial
        root.lastMode = mode || ""
        root._lastIdentity = identity || ""
        root.lastPixelWidth = pixelWidth || 0
        root.lastPixelHeight = pixelHeight || 0
        root.lastAvailable = true
        root.lastKind = kind
        root.lastPath = path
        root.lastPreview = preview
        if (kind === "video") root.feedback("Запись сохранена.", "Recording saved.")
        else root.feedback("Снимок сохранён.", "Screenshot saved.")
    }

    function commandFor(kind, path) {
        const args = ["python3", root.captureHelper, kind, path]
        if ((kind === "screen" || kind === "record") && Quickshell.screens.length === 1 && Quickshell.screens[0]?.name)
            args.push(Quickshell.screens[0].name)
        return args
    }

    function runCapture(kind) {
        if (root.busy || captureProc.running) return false
        const path = root.makeScreenshotPath()
        root.busy = true
        ++root._statusSerial
        root._feedback = null
        if (kind !== "area" && CompositorService.compositorId === "niri") {
            root._niriExpectedPath = path
            root._niriNotifyUntil = Date.now() + 10000
        }
        captureProc.target = path
        captureProc.kind = kind
        captureProc.command = root.commandFor(kind, path)
        captureProc.running = true
        return true
    }
    function captureArea() { return runCapture("area") }
    function captureScreen() { return runCapture("screen") }
    function captureWindow() { return runCapture("window") }

    function shouldSuppressNiriNotification(notif) {
        if (root._niriExpectedPath === "" || Date.now() > root._niriNotifyUntil) return false
        var app = String((notif && notif.appName) || "").toLowerCase()
        var summary = String((notif && notif.summary) || "").toLowerCase()
        var hay = String((notif && notif.appIcon) || "") + " "
            + String((notif && notif.image) || "") + " "
            + String((notif && notif.body) || "")
        return app === "niri" && summary.indexOf("screenshot") !== -1
            && hay.indexOf(root._niriExpectedPath) !== -1
    }

    function copyResult(kind, path, manual, identity) {
        if (!path || (kind !== "image" && kind !== "video") || clipboardProc.running) return false
        clipboardProc.manual = manual
        clipboardProc.target = path
        clipboardProc.serial = manual ? ++root._statusSerial : root._statusSerial
        clipboardProc.command = root.resultCommand("copy", kind, path, identity)
        clipboardProc.running = true
        return true
    }
    Process {
        id: clipboardProc
        property bool manual: false
        property int serial: 0
        property string target: ""
        onExited: (code, status) => {
            if (serial !== root._statusSerial) return
            if (code === 3 && status === 0) root.unavailable(target)
            else if (code !== 0 || status !== 0)
                root.feedback("Файл сохранён, но не скопирован. Проверьте файл и wl-copy.",
                                      "File saved but not copied. Check the file and wl-copy.")
            else if (manual) root.feedback("Скопировано в буфер обмена", "Copied to clipboard")
        }
    }

    Process {
        id: recordProc
        onExited: (code, status) => {
            const wasStop = root._stopRequested
            const forced = root._forceStopped
            const path = root.recordingPath
            root._stopRequested = false
            root._forceStopped = false
            root.recording = false
            root.recordingPath = ""
            stopTimer.stop()
            if (code === 127) {
                root.notifyError("Не найден wf-recorder или wl-screenrec.", "Install wf-recorder or wl-screenrec.")
            } else if (code === 6 && status === 0) {
                root.notifyError("Не удалось определить экран для записи.", "Could not identify the output to record.")
            } else if (!forced && ((code === 0 && status === 0) || (wasStop && (code === 2 || code === 130)))) {
                root.finalizing = true
                reviewProc.target = path
                reviewProc.command = ["python3", root.captureHelper, "review-video", path]
                reviewProc.running = true
            } else {
                root.notifyError("Запись прервана. Готовый файл не подтверждён: ", "Recording interrupted. File not confirmed: ", path)
            }
        }
    }
    Process {
        id: reviewProc
        property string target: ""
        stdout: StdioCollector { id: reviewOutput }
        onExited: (code, status) => {
            root.finalizing = false
            if (code !== 0 || status !== 0) {
                root.notifyError("Не найден готовый MP4-файл: ", "No finalized MP4 file found: ", target)
                return
            }
            let result = {}
            try { result = JSON.parse(reviewOutput.text) } catch (e) {}
            root.setResult("video", target, result.preview || "", "record", 0, 0, result.identity)
            root.notifyRecordingSaved(target, result.identity)
        }
    }

    Timer {
        id: stopTimer
        interval: 8000
        repeat: false
        onTriggered: if (recordProc.running) {
            root._forceStopped = true
            recordProc.signal(9)
        }
    }

    function startRecording() {
        if (root.recording || root.finalizing || recordProc.running) return false
        ++root._statusSerial
        root.recordingPath = root.makeRecordingPath()
        root._stopRequested = false
        root._forceStopped = false
        root._feedback = null
        recordProc.command = root.commandFor("record", root.recordingPath)
        root.recording = true
        recordProc.running = true
        return true
    }

    function stopRecording() {
        if (!root.recording || !recordProc.running || root._stopRequested) return
        root._stopRequested = true
        recordProc.signal(2)
        stopTimer.restart()
    }

    function toggleRecording() {
        if (root.recording) root.stopRecording()
        else root.startRecording()
    }
}
