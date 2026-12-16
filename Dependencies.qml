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
        { id: "network", cmds: ["nmcli"], title: "сеть (NetworkManager)", pkgs: ["networkmanager"], report: true },
        { id: "bluetooth", cmds: ["bluetoothctl"], title: "Bluetooth", pkgs: ["bluez-utils"], report: true },
        { id: "screenshots", cmds: ["grim", "slurp"], title: "скриншоты", pkgs: ["grim", "slurp"], report: true, all: true },
        { id: "record", cmds: ["wf-recorder", "wl-screenrec"], title: "запись экрана", pkgs: ["wf-recorder"], report: true },
        { id: "cava", cmds: ["cava"], title: "визуализатор", pkgs: ["cava"], report: true },
        { id: "niri", cmds: ["niri"], title: "Niri", pkgs: ["niri"], report: true },
        { id: "clipboard", cmds: ["wl-copy"], title: "буфер обмена", pkgs: ["wl-clipboard"], report: false },
        { id: "fd", cmds: ["fd"], title: "быстрый поиск файлов", pkgs: ["fd"], report: false },
        { id: "sensors", cmds: ["sensors"], title: "датчики", pkgs: ["lm_sensors"], report: false },
        { id: "brightnessctl", cmds: ["brightnessctl"], title: "яркость", pkgs: ["brightnessctl"], report: false },
        { id: "ddcutil", cmds: ["ddcutil"], title: "яркость DDC/CI", pkgs: ["ddcutil"], report: false },
        { id: "powerprofilesctl", cmds: ["powerprofilesctl"], title: "профили питания", pkgs: ["power-profiles-daemon"], report: false },
        { id: "headsetcontrol", cmds: ["headsetcontrol"], title: "гарнитуры", pkgs: ["headsetcontrol"], report: false },
        { id: "updates", cmds: ["pacman", "checkupdates"], title: "обновления", pkgs: ["pacman-contrib"], report: false }
    ]

    function has(cmd) {
        return root.found[String(cmd)] === true
    }

    function specById(id) {
        for (var i = 0; i < root.specs.length; i++) {
            if (root.specs[i].id === id) return root.specs[i]
        }
        return null
    }

    function _specAvailable(spec) {
        if (!spec) return false
        if (spec.all === true) {
            for (var i = 0; i < spec.cmds.length; i++) {
                if (!root.has(spec.cmds[i])) return false
            }
            return true
        }
        for (var j = 0; j < spec.cmds.length; j++) {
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
        for (var i = 0; i < root._missing.length; i++) {
            var s = root._missing[i]
            lines.push(s.pkgs.join(" ") + " — " + s.title)
        }
        NotificationService.addNotification({
            appName: "Забава",
            summary: "Не все зависимости установлены",
            body: "Некоторые функции ограничены. Установите: " + lines.join("; ") + ".",
            urgency: 1
        })
    }

    Process {
        id: checkProc
        command: ["bash", "-lc",
            "for c in nmcli bluetoothctl grim slurp wf-recorder wl-screenrec cava niri wl-copy fd sensors brightnessctl light ddcutil powerprofilesctl headsetcontrol pacman checkupdates; do " +
            "command -v \"$c\" >/dev/null 2>&1 && echo \"$c\"; done; true"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                var map = {}
                var lines = (this.text || "").split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var name = (lines[i] || "").trim()
                    if (name !== "") map[name] = true
                }
                root.found = map
                var miss = []
                for (var j = 0; j < root.specs.length; j++) {
                    var s = root.specs[j]
                    if (s.report === true && !root._specAvailable(s)) miss.push(s)
                }
                root._missing = miss
                root.ready = true
                if (root._pendingReport) root.reportMissing()
            }
        }
    }
}
