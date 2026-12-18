pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    width: 0
    height: 0

    property int count: 0
    property var packages: []
    property bool checking: false
    property double lastCheck: 0
    property string errorText: ""

    readonly property bool hasUpdates: root.count > 0

    function refresh() {
        if (stateProc.running) return
        root.checking = true
        stateProc.running = true
    }

    // Запускает полное обновление системы в терминале (нужен sudo).
    function upgrade() {
        Quickshell.execDetached(["/usr/bin/kitty", "-e", "bash", "-lc",
            "sudo pacman -Syu; echo; read -n1 -r -p 'Нажмите Enter, чтобы закрыть…'; echo"])
    }

    Process {
        id: stateProc
        // checkupdates безопаснее (не трогает БД), но требует pacman-contrib;
        // иначе — обычный список обновлений pacman.
        command: ["bash", "-lc",
            "if command -v checkupdates >/dev/null 2>&1; then checkupdates; else pacman -Qu; fi 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                var txt = (this.text || "").trim()
                var lines = txt === "" ? [] : txt.split("\n")
                var pkgs = []
                for (var i = 0; i < lines.length; i++) {
                    var l = lines[i].trim()
                    if (l !== "") pkgs.push(l)
                }
                root.packages = pkgs
                root.count = pkgs.length
                root.checking = false
                root.lastCheck = Date.now() / 1000
            }
        }
        onExited: (code, status) => { root.checking = false }
    }

    Timer {
        interval: 6 * 3600 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
