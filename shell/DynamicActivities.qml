pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Row {
    id: root
    required property bool active
    required property bool updatesModuleShown
    signal openPageRequested(string page)
    signal stopRecordingRequested()
    readonly property bool recordingShown: active && ScreenshotService.recording
    readonly property bool microphoneShown: active && MicrophoneActivity.inUse
    readonly property bool updatesShown: active && !updatesModuleShown && UpdatesService.hasUpdates
                                        && !(operationShown && operationKind === "packages")
    readonly property int deviceCount: btWatch.item?.connectedCount ?? 0
    readonly property bool devicesShown: active && deviceCount > 0
    readonly property string operationKind: !active ? "" : ScreenshotService.finalizing ? "capture"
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
        active: root.active
        source: "activities/IslandBluetooth.qml"
        asynchronous: true
    }
    readonly property bool dndShown: active && NotificationService.dnd
    readonly property bool timerShown: active && countdown.status !== "idle"
    readonly property string timerText: countdown.formatted()
    readonly property bool railTimerVisible: active && BarConfig.vertical && timerShown
    visible: recordingShown || microphoneShown || updatesShown || dndShown || timerShown || devicesShown || operationShown
    spacing: 4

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
            interval = (root.visible || root.railTimerVisible) ? ((ms - 1) % 1000) + 1 : ms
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

    onVisibleChanged: if (countdown.deadline) countdown.refresh()
    onRailTimerVisibleChanged: if (countdown.deadline) countdown.refresh()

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

    function activate(kind: string): void {
        if (kind === "timer" && root.timerShown) {
            if (countdown.pausedMs)
                timerIpc.resume()
            else
                timerIpc.pause()
        } else if (kind === "recording" && root.recordingShown)
            root.stopRecordingRequested()
        else if (kind === "microphone" && root.microphoneShown)
            root.openPageRequested("audio")
        else if (kind === "devices" && root.devicesShown)
            root.openPageRequested("bluetooth")
        else if (kind === "operation" && root.operationShown)
            root.openPageRequested(root.operationKind === "packages" ? "updates" : root.operationKind)
        else if (kind === "updates" && root.updatesShown)
            root.openPageRequested("updates")
        else if (kind === "dnd" && root.dndShown)
            root.openPageRequested("notifications")
    }

    component ActivityChip: Rectangle {
        id: chip
        required property string kind
        required property string label
        required property string actionName
        required property color ink
        readonly property bool recordMark: kind === "recording"
        width: Math.max(34, chipContent.implicitWidth + 16)
        height: 26
        radius: 13
        color: hit.containsMouse ? Theme.chipFillHover : Theme.chipFill
        opacity: hit.pressed ? 0.8 : 1
        Behavior on color { enabled: chip.visible && Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }
        BarHint { hovered: hit.containsMouse && !hit.pressed; label: chip.actionName }
        activeFocusOnTab: true
        border.color: activeFocus ? Theme.accent : "transparent"
        border.width: activeFocus ? 1 : 0
        Keys.onSpacePressed: root.activate(kind)
        Keys.onReturnPressed: root.activate(kind)
        Accessible.role: Accessible.Button
        Accessible.name: actionName
        Accessible.onPressAction: root.activate(chip.kind)

        Row {
            id: chipContent
            anchors.centerIn: parent
            spacing: 4

            Rectangle {
                visible: chip.recordMark
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 3.5
                color: Theme.red
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                color: chip.ink
                font.family: FontConfig.family
                font.pixelSize: Math.min(17, Math.round(11 * FontConfig.scale))
                font.bold: true
            }
        }

        MouseArea {
            id: hit
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.activate(chip.kind)
        }
    }

    ActivityChip {
        kind: "microphone"
        visible: root.microphoneShown
        label: "󰍬 " + I18n.t("Микрофон", "Mic")
        actionName: I18n.t("Микрофон используется · настройки звука", "Microphone in use · audio settings")
        ink: Theme.readableInk(Theme.green, Theme.chipFill)
    }
    ActivityChip {
        kind: "recording"
        visible: root.recordingShown
        label: I18n.t("ЗАП", "REC")
        actionName: I18n.t("Остановить запись экрана", "Stop screen recording")
        ink: Theme.fg
    }

    ActivityChip {
        kind: "timer"
        visible: root.timerShown
        label: (countdown.pausedMs ? "Ⅱ " : "◷ ") + countdown.formatted()
        actionName: (countdown.pausedMs ? I18n.t("Продолжить таймер", "Resume timer")
                                        : I18n.t("Приостановить таймер", "Pause timer"))
                    + ": " + countdown.formatted()
        ink: Theme.fg
    }

    ActivityChip {
        kind: "updates"
        visible: root.updatesShown
        label: "↑ " + (UpdatesService.count > 99 ? "99+" : String(UpdatesService.count))
        actionName: I18n.t("Открыть обновления", "Open Updates") + ": " + UpdatesService.count
        ink: Theme.fg
    }

    ActivityChip {
        kind: "devices"
        visible: root.devicesShown
        label: "BT " + root.deviceCount
        actionName: I18n.t("Подключённые устройства Bluetooth: ", "Connected Bluetooth devices: ") + root.deviceCount
        ink: Theme.fg
    }
    ActivityChip {
        kind: "operation"
        visible: root.operationShown
        label: root.operationKind === "capture" ? I18n.t("Видео…", "Video…")
            : root.operationKind === "shellupdates" ? "Git…" : "Pkg…"
        actionName: root.operationKind === "capture" ? I18n.t("Проверка записанного видео", "Checking recorded video")
            : root.operationKind === "shellupdates" ? I18n.t("Проверка версии Fenestra", "Checking Fenestra revision")
            : I18n.t("Проверка обновлений пакетов", "Checking package updates")
        ink: Theme.fg
    }

    ActivityChip {
        kind: "dnd"
        visible: root.dndShown
        label: I18n.t("НБ", "DND")
        actionName: I18n.t("Открыть уведомления: «Не беспокоить» включён", "Open Notifications: Do Not Disturb is on")
        ink: Theme.fg
    }
}
