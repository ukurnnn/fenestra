pragma ComponentBehavior: Bound
import QtQuick

Grid {
    id: root
    property int stackWidth: 0
    property bool compact: false
    readonly property bool stacked: stackWidth > 0
    columns: stacked ? 1 : children.length
    horizontalItemAlignment: Grid.AlignHCenter
    readonly property var icons: ({microphone:"󰍬", recording:"", updates:"󰚰", devices:"󰂯", operation:"󰑓", dnd:"󰂛"})
    required property bool active
    required property bool updatesModuleShown
    signal openPageRequested(string page)
    signal stopRecordingRequested()
    readonly property bool recordingShown: active && ScreenshotService.recording
    readonly property bool microphoneShown: active && MicrophoneActivity.inUse
    readonly property bool updatesShown: active && !updatesModuleShown && UpdatesService.hasUpdates
                                        && !(operationShown && operationKind === "packages")
    property bool verticalRail: BarConfig.vertical
    readonly property bool subscribed: active
    Component.onCompleted: IslandService.attach(root)
    Component.onDestruction: IslandService.detach(root)

    readonly property int deviceCount: IslandService.deviceCount
    readonly property bool devicesShown: active && deviceCount > 0
    readonly property string operationKind: active ? IslandService.operationKind : ""
    readonly property bool operationShown: active && IslandService.operationShown
    readonly property bool dndShown: active && NotificationService.dnd
    readonly property bool timerShown: active && IslandService.timerActive
    readonly property string timerText: IslandService.timerText
    readonly property bool railTimerVisible: active && verticalRail && timerShown
    visible: recordingShown || microphoneShown || updatesShown || dndShown || timerShown || devicesShown || operationShown
    spacing: 4

    function activate(kind: string): void {
        if (kind === "timer" && root.timerShown) {
            IslandService.toggleTimer()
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
        readonly property bool symbolOnly: root.compact && kind !== "timer"
        width: root.stacked ? root.stackWidth : symbolOnly ? 34 : Math.max(34, chipContent.implicitWidth + 16)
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
                visible: !chip.symbolOnly || !chip.recordMark
                text: chip.symbolOnly ? root.icons[chip.kind] : root.stacked && chip.kind === "timer"
                    ? root.timerText : chip.label
                width: root.stacked ? chip.width - 4 : implicitWidth
                horizontalAlignment: Text.AlignHCenter
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 8
                color: chip.ink
                font.family: FontConfig.family
                font.pixelSize: Math.min(17, Math.round((chip.symbolOnly ? 15 : 11) * FontConfig.scale))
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
        label: (IslandService.paused ? "Ⅱ " : "◷ ") + root.timerText
        actionName: (IslandService.paused ? I18n.t("Продолжить таймер", "Resume timer")
                                        : I18n.t("Приостановить таймер", "Pause timer"))
                    + ": " + root.timerText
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
