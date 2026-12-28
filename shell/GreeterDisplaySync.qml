import QtQuick
import Quickshell
import Quickshell.Io

// Only live, applied modes are eligible. The helper checks publisher ownership
// before contacting a compositor. Coalesce hotplug/scale bursts without polling.
Scope {
    id: root
    readonly property bool allowed: Quickshell.env("FENESTRA_TEST_IPC") !== "1"
        && Quickshell.env("FENESTRA_NO_GREETER_DISPLAY_SYNC") !== "1"
    readonly property string geometry: JSON.stringify(Quickshell.screens.map(
        s => [s.name, s.width, s.height, s.devicePixelRatio, s.orientation]))
    onGeometryChanged: if (allowed) settle.restart()
    Component.onCompleted: if (allowed) settle.restart()
    Timer {
        id: settle
        interval: 600
        onTriggered: {
            if (publisher.running) { publisher.queued = true; return }
            publisher.running = true
        }
    }
    Process {
        id: publisher
        property bool queued: false
        command: ["python3", "-I", "-B", "-S", Theme.repoDir + "/tools/greeter-palette.py", "publish-displays"]
        onExited: if (queued) { queued = false; settle.restart() }
    }
}
