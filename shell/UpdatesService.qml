pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    // Keep the original raw package list and counter for the bar and island.
    property int count: 0
    property var packages: []
    property var entries: []
    property double lastCheck: 0
    property string source: "" // Last successful check: checkupdates or pacman.
    property string errorKind: ""
    property string errorDetail: ""
    property string terminalError: ""
    readonly property bool hasUpdates: count > 0
    readonly property bool checking: stateProc.running
    readonly property bool openingTerminal: terminalProbe.running
    readonly property string errorText: {
        if (errorKind === "missing") return I18n.t("Не найдены checkupdates и pacman", "Neither checkupdates nor pacman is installed")
        if (errorKind === "format") return I18n.t("Не удалось прочитать список пакетов", "Could not read the package list")
        return errorKind ? I18n.t("Не удалось проверить пакеты", "Package check failed") : ""
    }

    function refresh() {
        if (!stateProc.running) stateProc.running = true
    }

    function upgrade() {
        if (terminalProbe.running) return
        terminalError = ""
        terminalProbe.running = true
    }

    function finishCheck(code, status, stdout, stderr) {
        const lines = stdout.trim().split(/\r?\n/)
        const backend = lines.shift()
        const diagnostic = stderr.trim()
        const emptyCode = backend === "checkupdates" ? 2 : 1
        const hasBackend = backend === "checkupdates" || backend === "pacman"
        const cleanEmpty = code === emptyCode && !diagnostic && !lines.length
        let problem = ""
        const raw = [], parsed = []
        if (!hasBackend && code === 127) problem = "missing"
        else if (!hasBackend || status !== 0 || (code !== 0 && !cleanEmpty) || diagnostic) problem = "check"
        else {
            for (const line of lines) {
                if (!line.trim()) continue
                const m = /^(\S+)\s+(\S+)\s+->\s+(\S+)(?:\s+(\[ignored\]))?$/.exec(line.trim())
                if (!m) { problem = "format"; break }
                // checkupdates omits IgnorePkg entries; match it in the local DB fallback.
                if (m[4]) continue
                raw.push(line.trim())
                parsed.push({ name: m[1], installed: m[2], available: m[3] })
            }
        }
        errorKind = problem
        errorDetail = problem ? diagnostic.split(/\r?\n/, 1)[0].slice(0, 240) : ""
        // A failed check must never turn last week's packages into today's "up to date".
        if (problem) return
        packages = raw
        entries = parsed
        count = raw.length
        source = backend
        lastCheck = Date.now() / 1000
    }

    Process {
        id: stateProc
        // checkupdates uses a separate database; -Qu only reads existing pacman databases.
        // Mark the chosen backend so its empty exit code and freshness stay unambiguous.
        command: ["/bin/sh", "-c",
            "if command -v checkupdates >/dev/null 2>&1; then echo checkupdates; exec checkupdates --nocolor; " +
            "elif command -v pacman >/dev/null 2>&1; then echo pacman; exec pacman -Qu --color never; " +
            "else exit 127; fi"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector { id: results }
        stderr: StdioCollector { id: errors }
        onExited: (code, status) => root.finishCheck(code, status, results.text, errors.text)
    }

    Process {
        id: terminalProbe
        // Only reached by an explicit click. Detach the interactive terminal so a shell
        // reload cannot interrupt pacman halfway through a transaction.
        command: ["/bin/sh", "-c",
            "command -v pacman >/dev/null && command -v sudo >/dev/null || exit 1; " +
            "for t in xdg-terminal-exec kitty foot alacritty konsole xterm; do " +
            "if command -v \"$t\" >/dev/null; then echo \"$t\"; exit 0; fi; done; exit 2"]
        stdout: StdioCollector { id: terminal }
        onExited: (code, status) => {
            if (status !== 0 || code !== 0) {
                root.terminalError = code === 1 ? "tools" : "terminal"
                return
            }
            const bin = terminal.text.trim()
            const args = bin === "xdg-terminal-exec" ? [bin] : [bin, "-e"]
            // Nothing is synchronized until the person confirms in their terminal.
            // No package names or repository output are passed to the command.
            args.push("/bin/sh", "-c",
                "printf 'sudo pacman -Syu\\n%s [y/N] ' \"$1\"; IFS= read -r answer || exit; " +
                "case $answer in y|Y|д|Д) ;; *) exit 0;; esac; " +
                "sudo pacman -Syu; rc=$?; printf '\\n%s\\n' \"$2\"; IFS= read -r _; exit \"$rc\"",
                "fenestra-pacman", I18n.t("Начать полное обновление?", "Start a full system upgrade?"),
                I18n.t("Нажмите Enter, чтобы закрыть терминал.", "Press Enter to close the terminal."))
            Quickshell.execDetached(args)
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
