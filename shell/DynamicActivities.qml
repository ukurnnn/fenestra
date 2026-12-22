import QtQuick

// Existing service bindings only: no timers, command launchers or extra polling.
Row {
    id: root
    required property bool active
    required property bool updatesModuleShown
    signal openPageRequested(string page)
    signal stopRecordingRequested()
    readonly property bool recordingShown: active && ScreenshotService.recording
    readonly property bool updatesShown: active && !updatesModuleShown && UpdatesService.hasUpdates
    readonly property bool dndShown: active && NotificationService.dnd
    visible: recordingShown || updatesShown || dndShown
    spacing: 4

    function activate(kind: string): void {
        if (kind === "recording" && root.recordingShown)
            root.stopRecordingRequested()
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
        kind: "recording"
        visible: root.recordingShown
        label: I18n.t("ЗАП", "REC")
        actionName: I18n.t("Остановить запись экрана", "Stop screen recording")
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
        kind: "dnd"
        visible: root.dndShown
        label: I18n.t("НБ", "DND")
        actionName: I18n.t("Открыть уведомления: «Не беспокоить» включён", "Open Notifications: Do Not Disturb is on")
        ink: Theme.fg
    }
}
