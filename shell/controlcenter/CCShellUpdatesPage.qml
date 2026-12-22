pragma ComponentBehavior: Bound
import QtQuick
import ".."

Flickable {
    id: shellPage
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: shellPage
        groups: [[checkButton, historyButton], changes]
    }
    readonly property bool selected: !!cc && cc.visible && cc.currentPage === "shellupdates"
    onSelectedChanged: if (selected) ShellUpdatesService.ensureFresh()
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
            text: "Fenestra · ukurnnn/fenestra · master"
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
                    text: I18n.t("Установлено: ", "Installed: ") + (ShellUpdatesService.installed.slice(0, 9) || "—")
                          + (ShellUpdatesService.dirty ? I18n.t(" (локальные изменения)", " (local changes)") : "")
                          + "  ·  master: " + (ShellUpdatesService.remote.slice(0, 9) || "—")
                }
                Label {
                    visible: ShellUpdatesService.status === "unknown"
                    text: I18n.t("В этой копии нет метки версии. Используйте install.sh --copy или --link из чистого клона.",
                                 "This copy has no revision stamp. Use install.sh --copy or --link from a clean checkout.")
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
            width: parent.width
            spacing: 8

            CCTile {
                id: checkButton
                width: (parent.width - parent.spacing) / 2
                height: Math.round(48 * FontConfig.scale)
                text: I18n.t("Проверить Fenestra", "Check Fenestra")
                enabled: !ShellUpdatesService.checking && !ShellUpdatesService.disabled
                keyboardFocused: shellPage.gridNavigation.focused && shellPage.cc.contentFocusIndex === 0
                onClicked: ShellUpdatesService.refresh()
            }
            CCTile {
                id: historyButton
                width: checkButton.width
                height: checkButton.height
                text: I18n.t("История на GitHub ↗", "History on GitHub ↗")
                keyboardFocused: shellPage.gridNavigation.focused && shellPage.cc.contentFocusIndex === 1
                onClicked: Qt.openUrlExternally("https://github.com/ukurnnn/fenestra/commits/master/")
            }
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
            text: I18n.t("Проверка только читает историю Fenestra. Файлы оболочки и пакеты pacman не меняются.",
                         "This check only reads Fenestra history. It does not change shell files or pacman packages.")
            font.pixelSize: Math.round(10 * FontConfig.scale)
            color: shellPage.cc?.detailInk ?? Theme.fgMuted
        }
    }
}
