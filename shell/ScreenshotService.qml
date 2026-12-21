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
    property string lastPath: ""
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

    function quote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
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
            image: path,
            preview: true,
            urgency: 1,
            actions: [openAction]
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
            actions: [openAction]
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
        command: ["bash", "-c", "true"]
        running: false
        property string kind: ""
        property string target: ""

        onExited: (code, status) => root.onCaptureExited(code)
    }

    function runCapture(kind, path, script) {
        if (captureProc.running || root.busy) return false
        root.busy = true
        root.message = ""
        captureProc.kind = kind
        captureProc.target = path
        captureProc.command = ["bash", "-lc", script]
        captureProc.running = true
        return true
    }

    function captureArea() {
        if (!Dependencies.has("slurp") || !Dependencies.has("grim")) {
            root.notifyError(I18n.t("Не найдены slurp или grim. Установите: pacman -S slurp grim", "Missing slurp or grim. Install with pacman -S slurp grim"))
            return false
        }
        var path = root.makeScreenshotPath()
        var dir = root.expandDirectory(root.directory)
        var script = "mkdir -p " + root.quote(dir) + " || exit 4\n"
            + "geom=$(slurp) || exit 2\n"
            + "[ -n \"$geom\" ] || exit 3\n"
            + "grim -g \"$geom\" " + root.quote(path) + " || exit 1\n"
            + root.waitForFile(path)
        return root.runCapture("area", path, script)
    }

    function waitForFile(path) {
        var q = root.quote(path)
        return "i=0; while [ ! -s " + q + " ] && [ $i -lt 100 ]; do sleep 0.02; i=$((i+1)); done\n"
            + "[ -s " + q + " ] || exit 5\n"
    }

    function captureScreen() {
        if (!Dependencies.has("grim") && !Dependencies.has("niri")) {
            root.notifyError(I18n.t("Не найдены grim или niri. Установите: pacman -S grim niri", "Missing grim or niri. Install with pacman -S grim niri"))
            return false
        }
        var path = root.makeScreenshotPath()
        var dir = root.expandDirectory(root.directory)
        root._niriNotifyUntil = Date.now() + 10000
        root._niriExpectedPath = path
        var script = "mkdir -p " + root.quote(dir) + " || exit 4\n"
            + "if command -v niri >/dev/null 2>&1; then\n"
            + "  niri msg action screenshot-screen --write-to-disk true --show-pointer false --path " + root.quote(path) + "\n"
            + "else\n"
            + "  grim " + root.quote(path) + "\n"
            + "fi\n"
            + root.waitForFile(path)
        return root.runCapture("screen", path, script)
    }

    function captureWindow() {
        if (!Dependencies.has("niri")) {
            root.notifyError(I18n.t("Не найден niri для снимка окна. Установите: pacman -S niri", "Missing niri. Install with pacman -S niri"))
            return false
        }
        var path = root.makeScreenshotPath()
        var dir = root.expandDirectory(root.directory)
        root._niriNotifyUntil = Date.now() + 10000
        root._niriExpectedPath = path
        var script = "mkdir -p " + root.quote(dir) + " || exit 4\n"
            + "if command -v niri >/dev/null 2>&1; then\n"
            + "  niri msg action screenshot-window --write-to-disk true --show-pointer false --path " + root.quote(path) + "\n"
            + "else\n"
            + "  echo 'niri not found' >&2; exit 127\n"
            + "fi\n"
            + root.waitForFile(path)
        return root.runCapture("window", path, script)
    }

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

    function onCaptureExited(code) {
        var kind = captureProc.kind
        var path = captureProc.target
        captureProc.kind = ""
        captureProc.target = ""
        root.busy = false

        if (code === 0) {
            root.lastPath = path
            clipboardProc.copyImage(path)
            root.notifyShot(path)
            return
        }
        if (code === 2 || code === 3) return
        if (code === 127) root.notifyError(I18n.t("Не найдены niri, grim или slurp. Установите зависимости.", "Missing niri, grim or slurp."))
        else root.notifyError(I18n.t("Не удалось сделать скриншот.", "Screenshot failed."))
    }

    Process {
        id: clipboardProc
        command: ["bash", "-c", "true"]
        running: false
        function copyImage(path) {
            command = ["bash", "-lc", "wl-copy --type image/png < " + root.quote(path)]
            running = true
        }
    }

    Process {
        id: recordProc
        command: ["bash", "-c", "true"]
        running: false

        onExited: (code, status) => {
            var wasStop = root._stopRequested
            var path = root.recordingPath
            root._stopRequested = false
            root.recording = false
            root.recordingPath = ""
            stopTimer.stop()
            if (code === 127) root.notifyError(I18n.t("Не найден wf-recorder или wl-screenrec. Установите один из них.", "Install wf-recorder or wl-screenrec."))
            else if (code === 0 || wasStop) root.notifyRecordingSaved(path)
            else root.notifyError(I18n.t("Запись экрана завершилась с ошибкой.", "Screen recording failed."))
        }
    }

    Timer {
        id: stopTimer
        interval: 3000
        repeat: false
        onTriggered: {
            if (recordProc.running) recordProc.signal(9)
        }
    }

    function startRecording() {
        if (root.recording || recordProc.running) return false
        if (!Dependencies.available("record")) {
            root.notifyError(I18n.t("Не найден wf-recorder или wl-screenrec. Установите один из них: pacman -S wf-recorder", "Install wf-recorder or wl-screenrec with pacman -S wf-recorder"))
            return false
        }
        var path = root.makeRecordingPath()
        var dir = root.expandDirectory(root.recordingDirectory)
        root.recordingPath = path
        root._stopRequested = false
        root.message = ""
        var script = "mkdir -p " + root.quote(dir) + " || exit 4\n"
            + "if command -v wf-recorder >/dev/null 2>&1; then\n"
            + "  exec wf-recorder -f " + root.quote(path) + "\n"
            + "elif command -v wl-screenrec >/dev/null 2>&1; then\n"
            + "  exec wl-screenrec -f " + root.quote(path) + "\n"
            + "else\n"
            + "  echo 'No screen recorder found' >&2; exit 127\n"
            + "fi"
        recordProc.command = ["bash", "-lc", script]
        root.recording = true
        recordProc.running = true
        return true
    }

    function stopRecording() {
        if (!root.recording || !recordProc.running) return
        root._stopRequested = true
        recordProc.signal(2)
        stopTimer.restart()
    }

    function toggleRecording() {
        if (root.recording) root.stopRecording()
        else root.startRecording()
    }
}
