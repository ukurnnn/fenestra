pragma ComponentBehavior: Bound
import QtQuick
import ".."

Flickable {
    id: shellPage
    property var cc: null
    property string pendingAction: ""
    property string expectedRevision: ""
    property string requestedRevision: ""
    function cancelConfirmation() { pendingAction = ""; expectedRevision = ""; requestedRevision = "" }
    function prepareUpdate() {
        if (!ShellUpdatesService.canInstall) return
        pendingAction = "update"
        expectedRevision = ShellUpdatesService.installed
        requestedRevision = ShellUpdatesService.remote
    }
    function prepareRollback() {
        if (!ShellUpdatesService.canRollback) return
        pendingAction = "rollback"
        expectedRevision = ShellUpdatesService.localRevision
    }
    function confirmAction() {
        if (pendingAction === "update") ShellUpdatesService.startUpdate(expectedRevision, requestedRevision)
        else if (pendingAction === "rollback") ShellUpdatesService.startRollback(expectedRevision)
        cancelConfirmation()
    }
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: shellPage
        groups: [[checkButton, historyButton], [updateButton, rollbackButton], changes]
    }
    readonly property bool selected: !!cc && cc.visible && cc.currentPage === "shellupdates"
    onSelectedChanged: if (selected) ShellUpdatesService.ensureFresh(); else cancelConfirmation()
    Component.onCompleted: if (selected) ShellUpdatesService.ensureFresh()
    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: body.implicitHeight

    component Label: Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: shellPage.cc?.labelInk ?? Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
    }

    Column {
        id: body
        width: shellPage.width
        spacing: 10
        bottomPadding: 16

        Label {
            objectName: "releaseHeader"
            text: "Fenestra · ukurnnn/fenestra · " + (ShellUpdatesService.installedVersion || I18n.t("версия неизвестна", "version unknown"))
            font.bold: true
        }

        Rectangle {
            width: parent.width
            height: summary.implicitHeight + 24
            radius: Theme.tileRadius
            color: Theme.chipFill
            border.color: Theme.chipFillHover

            Column {
                id: summary
                anchors.centerIn: parent
                width: parent.width - 24
                spacing: 6
                Label {
                    text: ShellUpdatesService.statusText
                    font.pixelSize: Math.round(15 * FontConfig.scale)
                    font.bold: true
                }
                Label {
                    visible: text !== ""
                    text: ShellUpdatesService.errorText
                    color: shellPage.cc?.detailInk ?? Theme.fgMuted
                }
                Label {
                    objectName: "releaseRevisionSummary"
                    text: I18n.t("Установлено: ", "Installed: ") + (ShellUpdatesService.installed.slice(0, 9) || "—")
                          + (ShellUpdatesService.dirty ? I18n.t(" (локальные изменения)", " (local changes)") : "")
                          + I18n.t("  ·  Доступно: ", "  ·  Available: ")
                          + (ShellUpdatesService.availableVersion ? ShellUpdatesService.availableVersion + " · " : "")
                          + (ShellUpdatesService.remote.slice(0, 9) || "—")
                }
                Label {
                    visible: !!ShellUpdatesService.latestRelease
                    text: I18n.t("Последний релиз: ", "Latest release: ") + ShellUpdatesService.latestRelease
                          + (!ShellUpdatesService.releaseChecked ? I18n.t(" (из сборки)", " (bundled)") : "")
                    color: shellPage.cc?.detailInk ?? Theme.fgMuted
                }
                Label {
                    visible: ShellUpdatesService.status === "unknown"
                    text: I18n.t("В этой копии нет метки версии. Остановите оболочку и выполните install.sh --update из чистого актуального клона, чтобы сохранить настройки.",
                                 "This copy has no revision stamp. Stop the shell and run install.sh --update from a clean, current checkout to preserve settings.")
                }
                Label {
                    visible: ShellUpdatesService.lastCheck > 0
                    text: (ShellUpdatesService.errorText ? I18n.t("Сохранённые данные от ", "Cached result from ")
                                                        : I18n.t("Проверено: ", "Checked: "))
                          + Qt.formatDateTime(new Date(ShellUpdatesService.lastCheck), "dd.MM HH:mm")
                    font.pixelSize: Math.round(10 * FontConfig.scale)
                    color: shellPage.cc?.detailInk ?? Theme.fgMuted
                }
            }
        }

        Row {
            width: Math.min(parent.width, Math.round(460 * FontConfig.scale))
            spacing: 8

            CCAction {
                id: checkButton
                kind: updateButton.enabled ? CCAction.Secondary : CCAction.Primary
                width: (parent.width - parent.spacing) / 2
                height: Math.round(48 * FontConfig.scale)
                inlineContent: true
                icon: "󰑐"
                text: I18n.t("Проверить Fenestra", "Check Fenestra")
                enabled: !ShellUpdatesService.checking && !ShellUpdatesService.disabled && !ShellUpdatesService.updating && !shellPage.pendingAction
                keyboardFocused: shellPage.gridNavigation.focused && shellPage.cc.contentFocusIndex === 0
                onClicked: ShellUpdatesService.refresh()
            }
            CCAction {
                id: historyButton
                kind: CCAction.Link
                width: checkButton.width
                height: checkButton.height
                inlineContent: true
                icon: "󰊤"
                text: I18n.t("История на GitHub ↗", "History on GitHub ↗")
                keyboardFocused: shellPage.gridNavigation.focused && shellPage.cc.contentFocusIndex === 1
                onClicked: Qt.openUrlExternally("https://github.com/ukurnnn/fenestra/commits/master/")
            }
        }

        Row {
            width: Math.min(parent.width, Math.round(460 * FontConfig.scale))
            spacing: 8
            CCAction {
                id: updateButton
                kind: shellPage.pendingAction === "rollback" ? CCAction.Destructive : CCAction.Primary
                width: (parent.width - parent.spacing) / 2
                height: checkButton.height
                inlineContent: true
                icon: shellPage.pendingAction ? "󰄬" : "󰚰"
                text: shellPage.pendingAction ? I18n.t("Подтвердить", "Confirm") : I18n.t("Обновить Fenestra", "Update Fenestra")
                active: enabled
                enabled: shellPage.pendingAction === "rollback" ? ShellUpdatesService.canRollback : ShellUpdatesService.canInstall
                keyboardFocused: shellPage.gridNavigation.focused && shellPage.cc.contentFocusIndex === 2
                onClicked: shellPage.pendingAction ? shellPage.confirmAction() : shellPage.prepareUpdate()
            }
            CCAction {
                id: rollbackButton
                kind: shellPage.pendingAction ? CCAction.Link : CCAction.Secondary
                width: updateButton.width
                height: updateButton.height
                inlineContent: true
                icon: shellPage.pendingAction ? "󰅖" : "󰕌"
                text: shellPage.pendingAction ? I18n.t("Отмена", "Cancel") : I18n.t("Откатить версию", "Roll back version")
                enabled: !!shellPage.pendingAction || ShellUpdatesService.canRollback
                keyboardFocused: shellPage.gridNavigation.focused && shellPage.cc.contentFocusIndex === 3
                onClicked: shellPage.pendingAction ? shellPage.cancelConfirmation() : shellPage.prepareRollback()
            }
        }
        Label {
            visible: !!shellPage.pendingAction
            text: shellPage.pendingAction === "update"
                ? I18n.t("Установить ", "Install ") + (ShellUpdatesService.availableVersion ? ShellUpdatesService.availableVersion + " · " : "") + shellPage.requestedRevision.slice(0, 9)
                    + I18n.t("? Настройки сохранятся, оболочка перезапустится. Если запуск не удастся, вернётся предыдущая версия.", "? Settings are preserved and the shell restarts. A failed launch restores the previous version.")
                : I18n.t("Вернуть предыдущую копию? Настройки из резервной копии будут восстановлены, текущие останутся в сохранённой копии.", "Restore the previous copy? Previous settings return; current ones remain in the exchanged backup.")
            font.bold: true
        }
        Label { visible: !!text; text: ShellUpdatesService.updateStateText; font.bold: true }
        Label { visible: !!text; text: ShellUpdatesService.updateErrorText; color: shellPage.cc?.detailInk ?? Theme.fgMuted }
        Label { visible: !!text; text: ShellUpdatesService.updateReason; color: shellPage.cc?.detailInk ?? Theme.fgMuted }
        Label {
            visible: !!ShellUpdatesService.updateInfo.recovery?.name
            text: I18n.t("Резервная копия: ", "Recovery copy: ") + (ShellUpdatesService.updateInfo.recovery?.name || "")
            font.pixelSize: Math.round(10 * FontConfig.scale)
        }

        Label {
            visible: !ShellUpdatesService.commits.length && !!ShellUpdatesService.snapshot.tip
            text: I18n.t("Последний коммит в master: ", "Latest commit on master: ") + (ShellUpdatesService.snapshot.tip || "")
        }
        Label {
            visible: ShellUpdatesService.commits.length > 0
            text: I18n.t("Изменения в master", "Changes on master") + " · "
                  + ShellUpdatesService.commits.length + " / " + ShellUpdatesService.count
            font.bold: true
        }
        Repeater {
            id: changes
            model: ShellUpdatesService.commits
            delegate: Rectangle {
                id: revision
                required property var modelData
                required property int index
                width: body.width
                height: subject.implicitHeight + 18
                radius: Theme.tileRadius
                color: Theme.chipFill
                border.color: shellPage.gridNavigation.isFocused(changes, index) ? Theme.accent : Theme.chipFillHover

                Label {
                    id: subject
                    anchors.centerIn: parent
                    width: parent.width - 20
                    text: revision.modelData.sha.slice(0, 8) + "  " + revision.modelData.subject
                }
            }
        }
        Label {
            text: I18n.t("Проверка ничего не меняет. Обновление запускается только после подтверждения и не меняет композитор или пакеты pacman.",
                         "Checking changes nothing. Updating requires confirmation and never changes the compositor or pacman packages.")
            font.pixelSize: Math.round(10 * FontConfig.scale)
            color: shellPage.cc?.detailInk ?? Theme.fgMuted
        }
    }
}
