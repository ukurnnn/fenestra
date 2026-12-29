pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

BarService {
    id: root
    readonly property int deviceCount: btWatch.item?.connectedCount ?? 0
    readonly property string operationKind: !requested ? "" : ScreenshotService.finalizing ? "capture"
        : ShellUpdatesService.checking ? "shellupdates" : UpdatesService.checking ? "packages" : ""
    readonly property bool operationShown: !!operationKind && settledOperation === operationKind
    property string settledOperation: ""
    onOperationKindChanged: {
        settledOperation = ""
        if (operationKind) settle.restart()
        else settle.stop()
    }
    Timer { id: settle; interval: 800; onTriggered: root.settledOperation = root.operationKind }
    Loader {
        id: btWatch
        active: root.requested
        source: "activities/IslandBluetooth.qml"
        asynchronous: true
    }
    // A hidden countdown needs just one wakeup, at the deadline.
    Timer {
        id: countdown
        property double deadline: 0
        property int pausedMs: 0
        property int displaySeconds: 0
        readonly property string status: deadline ? "running" : pausedMs ? "paused" : "idle"

        function leftMs(): int {
            return deadline ? Math.max(0, deadline - Date.now()) : pausedMs
        }

        function refresh(): void {
            stop()
            const ms = leftMs()
            displaySeconds = Math.ceil(ms / 1000)
            if (!deadline)
                return
            if (ms === 0) {
                deadline = 0
                NotificationService.addNotification({
                    appName: I18n.t("Таймер", "Timer"),
                    summary: I18n.t("Время вышло", "Time’s up"),
                    body: "",
                    urgency: 1
                })
                return
            }
            interval = root.requested ? ((ms - 1) % 1000) + 1 : ms
            start()
        }

        function formatted(): string {
            const hours = Math.floor(displaySeconds / 3600)
            const minutes = Math.floor(displaySeconds / 60) % 60
            return (hours ? hours + ":" : "") + String(minutes).padStart(2, "0")
                + ":" + String(displaySeconds % 60).padStart(2, "0")
        }

        onTriggered: refresh()
    }

    onRequestedChanged: if (countdown.deadline) countdown.refresh()
    readonly property bool timerActive: countdown.status !== "idle"
    readonly property bool paused: countdown.status === "paused"
    readonly property string timerText: countdown.formatted()
    function toggleTimer() {
        if (paused) timerIpc.resume()
        else timerIpc.pause()
    }

    IpcHandler {
        id: timerIpc
        target: "timer"

        function start(seconds: int): bool {
            if (seconds < 1 || seconds > 86400)
                return false
            countdown.deadline = Date.now() + seconds * 1000
            countdown.pausedMs = 0
            countdown.refresh()
            return true
        }

        function pause(): bool {
            if (!countdown.deadline)
                return false
            countdown.pausedMs = countdown.leftMs()
            if (countdown.pausedMs)
                countdown.deadline = 0
            countdown.refresh()
            return countdown.pausedMs > 0
        }

        function resume(): bool {
            if (!countdown.pausedMs)
                return false
            countdown.deadline = Date.now() + countdown.pausedMs
            countdown.pausedMs = 0
            countdown.refresh()
            return true
        }

        function cancel(): void {
            countdown.deadline = 0
            countdown.pausedMs = 0
            countdown.refresh()
        }

        function status(): string { return countdown.status }
        function remaining(): int { return Math.ceil(countdown.leftMs() / 1000) }
    }
}
