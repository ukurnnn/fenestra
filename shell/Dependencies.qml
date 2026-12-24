pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Единая проверка внешних зависимостей: один вызов на старте вместо
// десятков «command -v» в сервисах. Модули спрашивают available(id), а
// пользователь получает не больше одного уведомления о нехватке за сессию.
Item {
    id: root
    visible: false
    width: 0
    height: 0

    property var found: ({})
    property bool ready: false
    property bool _notified: false
    property bool _pendingReport: false
    property var _missing: []

    // all: true — нужны все команды, иначе достаточно любой из списка.
    readonly property var specs: [
        { id: "network", cmds: ["nmcli"], title: I18n.t("сеть (NetworkManager)", "network (NetworkManager)"), pkgs: ["networkmanager"], report: true },
        { id: "bluetooth", cmds: ["bluetoothctl"], title: "Bluetooth", pkgs: ["bluez", "bluez-utils"], report: true },
        { id: "screenshots", cmds: ["grim", "slurp"], title: I18n.t("скриншоты", "screenshots"), pkgs: ["grim", "slurp"], report: true, all: true },
        { id: "record", cmds: ["wf-recorder", "wl-screenrec"], title: I18n.t("запись экрана", "screen recording"), pkgs: ["wf-recorder"], report: true },
        { id: "cava", cmds: ["cava"], title: I18n.t("визуализатор", "visualizer"), pkgs: ["cava"], report: true },
        { id: "niri", cmds: ["niri"], title: "Niri", pkgs: ["niri"], report: CompositorService.compositorId === "niri" },
        { id: "clipboard", cmds: ["wl-copy", "wl-paste", "cliphist"], all: true, title: I18n.t("буфер обмена", "clipboard"), pkgs: ["wl-clipboard", "cliphist"], report: false },
        { id: "fd", cmds: ["fd"], title: I18n.t("быстрый поиск файлов", "fast file search"), pkgs: ["fd"], report: false },
        { id: "sensors", cmds: ["sensors"], title: I18n.t("датчики", "sensors"), pkgs: ["lm_sensors"], report: false },
        { id: "brightnessctl", cmds: ["brightnessctl"], title: I18n.t("яркость", "brightness"), pkgs: ["brightnessctl"], report: false },
        { id: "ddcutil", cmds: ["ddcutil"], title: I18n.t("яркость DDC/CI", "DDC/CI brightness"), pkgs: ["ddcutil"], report: false },
        { id: "powerprofilesctl", cmds: ["powerprofilesctl"], title: I18n.t("профили питания", "power profiles"), pkgs: ["power-profiles-daemon"], report: false },
        { id: "headsetcontrol", cmds: ["headsetcontrol"], title: I18n.t("гарнитуры", "headsets"), pkgs: ["headsetcontrol"], report: false },
        { id: "audioTools", cmds: ["wpctl", "pactl"], all: true, title: "Audio CLI", pkgs: ["wireplumber", "libpulse"], report: false },
        { id: "gpuInfo", cmds: ["lspci"], title: "PCI", pkgs: ["pciutils"], report: false },
        { id: "openFile", cmds: ["xdg-open"], title: "Open file", pkgs: ["xdg-utils"], report: false },
        { id: "videoPreview", cmds: ["ffmpeg", "ffprobe"], all: true, title: "Video previews", pkgs: ["ffmpeg"], report: false },
        { id: "wallpaper", cmds: ["matugen"], title: "Wallpaper palette", pkgs: ["matugen"], report: false },
        // Client availability only; whether a daemon is running is checked on demand.
        { id: "wallpaperBackend", cmds: ["awww", "swww"], title: I18n.t("выбор обоев", "wallpaper picker"), pkgs: ["awww|swww"], report: false },
        { id: "light", cmds: ["light"], title: "Backlight", pkgs: ["light"], report: false },
        { id: "updates", cmds: ["pacman", "checkupdates"], title: I18n.t("обновления", "updates"), pkgs: ["pacman-contrib"], report: false }
    ]

    function has(cmd) {
        return root.found[String(cmd)] === true
    }

    function specById(id) {
        for (let i = 0; i < root.specs.length; i++) {
            if (root.specs[i].id === id) return root.specs[i]
        }
        return null
    }

    function _specAvailable(spec) {
        if (!spec) return false
        if (spec.all === true) {
            for (let i = 0; i < spec.cmds.length; i++) {
                if (!root.has(spec.cmds[i])) return false
            }
            return true
        }
        for (let j = 0; j < spec.cmds.length; j++) {
            if (root.has(spec.cmds[j])) return true
        }
        return false
    }

    function available(id) {
        return root._specAvailable(root.specById(id))
    }

    // Вызывается один раз при старте: покажет одно уведомление, если чего-то нет.
    function reportMissing() {
        if (root._notified) return
        if (!root.ready) {
            root._pendingReport = true
            return
        }
        root._notified = true
        root._pendingReport = false
        if (!root._missing || root._missing.length === 0) return
        var lines = []
        for (let i = 0; i < root._missing.length; i++) {
            let s = root._missing[i]
            lines.push(s.pkgs.join(" ") + " — " + s.title)
        }
        NotificationService.addNotification({
            appName: I18n.t("Забава", "Zabava"),
            summary: I18n.t("Не все зависимости установлены", "Missing dependencies"),
            body: I18n.t("Некоторые функции ограничены. Установите: ", "Some features are unavailable. Install: ") + lines.join("; ") + ".",
            urgency: 1
        })
    }

    Process {
        id: checkProc
        // Inspect the shell process's PATH, not a login profile from another session.
        command: {
            const names = []
            for (const spec of root.specs) {
                if (spec.id === "niri" && !spec.report) continue
                for (const cmd of spec.cmds) if (names.indexOf(cmd) < 0) names.push(cmd)
            }
            return ["/bin/sh", "-c", 'for c do command -v "$c" >/dev/null 2>&1 && echo "$c"; done; exit 0',
                "fenestra-dependencies"].concat(names)
        }
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                var map = {}
                var lines = (this.text || "").split("\n")
                for (let i = 0; i < lines.length; i++) {
                    let name = (lines[i] || "").trim()
                    if (name !== "") map[name] = true
                }
                root.found = map
                var miss = []
                for (let j = 0; j < root.specs.length; j++) {
                    let s = root.specs[j]
                    if (s.report === true && !root._specAvailable(s)) miss.push(s)
                }
                root._missing = miss
                root.ready = true
                if (root._pendingReport) root.reportMissing()
            }
        }
    }
}
