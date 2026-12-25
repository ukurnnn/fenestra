// Opt-in data export only; the publisher verifies the administrator-owned
// share and this account's ownership. No polling, privilege or login service.
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    // Tests have isolated XDG homes; never let their synthetic palettes reach
    // an opted-in real login seat. A dedicated fixture may opt in only after
    // relocating its copied publisher to a private directory.
    property bool allowExport: Quickshell.env("FENESTRA_TEST_IPC") !== "1"
        && Quickshell.env("FENESTRA_NO_GREETER_PALETTE_SYNC") !== "1"
    property string lastSignature: ""
    function queue() {
        if (!root.allowExport) return
        const signature = JSON.stringify(Theme.matugenColors)
        if (signature !== "{}" && signature !== root.lastSignature)
            debounce.restart()
    }
    Component.onCompleted: Qt.callLater(queue)
    Connections {
        target: Theme
        function onMatugenColorsChanged() { root.queue() }
    }
    Timer {
        id: debounce
        interval: 200
        onTriggered: {
            if (!root.allowExport) return
            if (publisher.running) { restart(); return }
            const signature = JSON.stringify(Theme.matugenColors)
            if (signature === "{}" || signature === root.lastSignature) return
            root.lastSignature = signature
            publisher.running = true
        }
    }
    Process {
        id: publisher
        command: ["python3", "-I", "-B", "-S", Theme.repoDir + "/tools/greeter-palette.py", "publish"]
        onExited: (_code, _status) => root.queue()
    }
}
