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
        // A successful empty check has a distinct exit code in each backend.
        command: ["bash", "-lc",
            "if command -v checkupdates >/dev/null 2>&1; then checkupdates || test $? -eq 2; " +
            "elif command -v pacman >/dev/null 2>&1; then pacman -Qu || test $? -eq 1; " +
            "else exit 127; fi"]
        stdout: StdioCollector { id: results }
        stderr: StdioCollector { id: errors }
        onExited: (code, status) => {
            root.checking = false
            if (code !== 0 || status !== 0 || (!results.text.trim() && errors.text.trim())) {
                // Keep the last successful list and its timestamp on errors.
                root.errorText = code === 127 ? I18n.t("Нет checkupdates или pacman", "Neither checkupdates nor pacman is installed") : I18n.t("Не удалось проверить обновления", "Could not check for updates")
                return
            }
            root.errorText = ""
            root.packages = results.text.split("\n").map(line => line.trim()).filter(line => line !== "")
            root.count = root.packages.length
            root.lastCheck = Date.now() / 1000
        }
    }

    Timer {
        interval: 6 * 3600 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
