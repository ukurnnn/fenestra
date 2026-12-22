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
    property bool finalizing: false
    property bool _forceStopped: false
    readonly property bool stopping: root._stopRequested
    readonly property bool copying: clipboardProc.running
    readonly property string captureHelper: decodeURIComponent(String(Qt.resolvedUrl("tools/capture.py")).replace(/^file:\/\//, ""))
    property string message: ""
    property bool _stopRequested: false
    property bool _configSanitized: false
    property double _niriNotifyUntil: 0
    property string _niriExpectedPath: ""

    readonly property string repoDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")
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

    function openLast() {
        if (root.lastPath === "") return false
        Quickshell.execDetached(["xdg-open", root.lastPath])
        return true
    }

    function copyLast() {
        return copyResult(root.lastKind, root.lastPath, true)
    }

    function makeScreenshotPath() {
        return makePath(root.directory, "Screenshot", ".png")
    }

    function makeRecordingPath() {
        return makePath(root.recordingDirectory, "Recording", ".mp4")
    }

    function setDirectory(v) {
        var p = normalizeDirectory(v)
        if (!validDirectory(p)) {
            root.message = I18n.t("Путь должен быть абсолютным или начинаться с ~/", "Path must be absolute or start with ~/")
            return false
        }
        root.directory = p
        root.message = I18n.t("Сохранено", "Saved")
        root.save()
        return true
    }

    function setRecordingDirectory(v) {
        var p = normalizeDirectory(v)
        if (!validDirectory(p)) {
            root.message = I18n.t("Путь должен быть абсолютным или начинаться с ~/", "Path must be absolute or start with ~/")
            return false
        }
        root.recordingDirectory = p
        root.message = I18n.t("Сохранено", "Saved")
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

    function notifyShot(path) {
        if (!root.showNotification) return
        var openAction = {
            identifier: "open",
            text: I18n.t("Открыть", "Open"),
            invoke: function() { Quickshell.execDetached(["xdg-open", path]) }
        }
        NotificationService.addNotification({
            appName: I18n.t("Скриншоты", "Screenshots"),
            summary: I18n.t("Скриншот сохранён", "Screenshot saved"),
            body: path,
            image: root.fileUrl(path),
            preview: true,
            urgency: 1,
            actions: [openAction, {identifier: "copy", text: I18n.t("Копировать", "Copy"),
                invoke: function() { root.copyResult("image", path, true) }}]
        })
    }

    function notifyRecordingSaved(path) {
        if (!root.showNotification) return
        var openAction = {
            identifier: "open",
            text: I18n.t("Открыть", "Open"),
            invoke: function() { Quickshell.execDetached(["xdg-open", path]) }
        }
        NotificationService.addNotification({
            appName: I18n.t("Запись экрана", "Screen recording"),
            summary: I18n.t("Запись сохранена", "Recording saved"),
            body: path,
            urgency: 1,
            actions: [openAction, {identifier: "copy", text: I18n.t("Копировать файл", "Copy file"),
                invoke: function() { root.copyResult("video", path, true) }}]
        })
    }

    function notifyError(text) {
        root.message = text
        NotificationService.addNotification({
            appName: I18n.t("Скриншоты", "Screenshots"),
            summary: I18n.t("Не удалось выполнить действие", "Action failed"),
            body: text,
            urgency: 1
        })
    }

    Process {
        id: captureProc
        property string kind: ""
        property string target: ""
        onExited: (code, status) => {
            const path = target
            target = ""
            root.busy = false
            if (code === 0 && status === 0) {
                root.setResult("image", path, root.fileUrl(path))
                // Niri also sets the selection itself. wl-copy remains optional.
                if (!Dependencies.ready || Dependencies.has("wl-copy")) root.copyResult("image", path, false)
                root.notifyShot(path)
            } else if (!(code === 2 && status === 0)) {
                if (code === 6) root.notifyError(I18n.t("Не удалось определить окно или экран для захвата. Рабочий стол не снят.", "No capture target was available. The desktop was not captured."))
                else if (code === 127) root.notifyError(I18n.t("Не найден инструмент захвата для этой сессии.", "A capture tool required by this session is missing."))
                else if (captureProc.kind === "window" && CompositorService.compositorId === "hyprland")
                    root.notifyError(I18n.t("Снимок окна не сохранён. Проверьте папку и поддержку grim -T.", "Window capture was not saved. Check the folder and support for grim -T."))
                else root.notifyError(I18n.t("Снимок не сохранён. Проверьте выбранный экран и папку.", "Screenshot not saved. Check the selected screen and folder."))
            }
        }
    }

    function setResult(kind, path, preview) {
        root.lastKind = kind
        root.lastPath = path
        root.lastPreview = preview
        root.message = I18n.t("Сохранено: ", "Saved: ") + path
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
        root.message = ""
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

    function copyResult(kind, path, manual) {
        if (!path || (kind !== "image" && kind !== "video") || clipboardProc.running) return false
        clipboardProc.manual = manual
        clipboardProc.command = ["python3", root.captureHelper, "copy-" + kind, path]
        clipboardProc.running = true
        return true
    }
    Process {
        id: clipboardProc
        property bool manual: false
        onExited: (code, status) => {
            if (code !== 0 || status !== 0)
                root.message = I18n.t("Файл сохранён, но не скопирован. Проверьте файл и wl-copy.",
                                      "File saved but not copied. Check the file and wl-copy.")
            else if (manual) root.message = I18n.t("Скопировано в буфер обмена", "Copied to clipboard")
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
                root.notifyError(I18n.t("Не найден wf-recorder или wl-screenrec.", "Install wf-recorder or wl-screenrec."))
            } else if (code === 6 && status === 0) {
                root.notifyError(I18n.t("Не удалось определить экран для записи.", "Could not identify the output to record."))
            } else if (!forced && ((code === 0 && status === 0) || (wasStop && (code === 2 || code === 130)))) {
                root.finalizing = true
                reviewProc.target = path
                reviewProc.command = ["python3", root.captureHelper, "review-video", path]
                reviewProc.running = true
            } else {
                root.notifyError(I18n.t("Запись прервана. Готовый файл не подтверждён: ", "Recording interrupted. File not confirmed: ") + path)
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
                root.notifyError(I18n.t("Не найден готовый MP4-файл: ", "No finalized MP4 file found: ") + target)
                return
            }
            let thumbnail = ""
            try { thumbnail = JSON.parse(reviewOutput.text).preview || "" } catch (e) {}
            root.setResult("video", target, thumbnail)
            root.notifyRecordingSaved(target)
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
        root.recordingPath = root.makeRecordingPath()
        root._stopRequested = false
        root._forceStopped = false
        root.message = ""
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
