pragma ComponentBehavior: Bound
import QtQuick
import ".."

ListView {
    id: view
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: view
        groups: [view.headerItem ? [view.headerItem.checkButton, view.headerItem.upgradeButton] : [], view]
        listView: view
    }

    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    model: UpdatesService.entries
    reuseItems: true
    spacing: 4

    // CCGridNavigation scrolls virtualized package rows into view. Its first
    // group is the action row inside the scrollable header.
    function revealAction() {
        if (!gridNavigation.focused || !cc || cc.contentFocusIndex > 1 || !headerItem) return
        const button = headerItem.checkButton
        const top = contentItem.mapFromItem(button, 0, 0).y
        if (top < contentY || top + button.height > contentY + height)
            contentY = Math.max(originY - headerItem.height, top - Math.max(4, (height - button.height) / 2))
    }

    Connections {
        target: view.cc
        function onContentFocusIndexChanged() { Qt.callLater(view.revealAction) }
        function onNavZoneChanged() { Qt.callLater(view.revealAction) }
    }

    component Label: Text {
        color: Theme.fg
        textFormat: Text.PlainText
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
        wrapMode: Text.Wrap
    }

    header: Column {
        id: header
        property alias checkButton: checkButton
        property alias upgradeButton: upgradeButton
        width: view.width
        spacing: 8
        bottomPadding: 6

        Rectangle {
            width: parent.width
            height: summary.implicitHeight + 24
            radius: Theme.tileRadius
            color: Theme.chipFill
            border.color: Theme.chipFillHover

            Column {
                id: summary
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 12
                spacing: 4

                Label {
                    width: parent.width
                    text: I18n.t("Системные пакеты · pacman", "System packages · pacman")
                    color: Theme.fgMuted
                    font.pixelSize: Math.round(11 * FontConfig.scale)
                }
                Label {
                    width: parent.width
                    text: UpdatesService.checking ? I18n.t("Проверяем пакеты…", "Checking packages…")
                        : UpdatesService.errorText ? UpdatesService.errorText
                        : !UpdatesService.lastCheck ? I18n.t("Проверка ещё не выполнена", "Not checked yet")
                        : UpdatesService.hasUpdates ? I18n.t("Пакетов к обновлению: ", "Packages to upgrade: ") + UpdatesService.count
                        : UpdatesService.source === "pacman" ? I18n.t("В локальной базе обновлений нет", "No updates in the local database")
                        : I18n.t("Обновлений для пакетов нет", "No package updates available")
                    font.bold: true
                    font.pixelSize: Math.round(16 * FontConfig.scale)
                }
                Label {
                    visible: UpdatesService.errorDetail !== ""
                    width: parent.width
                    text: UpdatesService.errorDetail
                    color: Theme.fgMuted
                    font.pixelSize: Math.round(11 * FontConfig.scale)
                }
                Label {
                    visible: UpdatesService.lastCheck > 0
                    width: parent.width
                    text: I18n.t("Последняя успешная проверка: ", "Last successful check: ")
                          + Qt.formatDateTime(new Date(UpdatesService.lastCheck * 1000), "dd.MM HH:mm")
                    color: Theme.fgMuted
                    font.pixelSize: Math.round(11 * FontConfig.scale)
                }
                Label {
                    visible: UpdatesService.source !== ""
                    width: parent.width
                    text: UpdatesService.source === "pacman"
                        ? I18n.t("pacman -Qu читает локальную базу. Для свежих данных установите pacman-contrib.",
                                 "pacman -Qu reads cached data. Install pacman-contrib to check the repositories.")
                        : I18n.t("Источник: checkupdates · отдельная база репозиториев",
                                 "Source: checkupdates · separate repository database")
                    color: Theme.fgMuted
                    font.pixelSize: Math.round(11 * FontConfig.scale)
                }
            }
        }

        Row {
            width: Math.min(parent.width, Math.round(440 * FontConfig.scale))
            spacing: 8

            CCAction {
                id: checkButton
                kind: UpdatesService.hasUpdates ? CCAction.Secondary : CCAction.Primary
                width: (parent.width - parent.spacing) / 2
                height: Math.max(44, Math.round(42 * FontConfig.scale))
                inlineContent: true
                icon: "󰑐"
                text: I18n.t("Проверить пакеты", "Check packages")
                keyboardFocused: view.gridNavigation.focused && view.cc.contentFocusIndex === 0
                enabled: !UpdatesService.checking
                onClicked: UpdatesService.refresh()
            }
            CCAction {
                id: upgradeButton
                kind: UpdatesService.hasUpdates ? CCAction.Primary : CCAction.Secondary
                width: (parent.width - parent.spacing) / 2
                height: checkButton.height
                inlineContent: true
                icon: "󰚰"
                text: I18n.t("Обновить систему", "Upgrade system")
                active: UpdatesService.hasUpdates
                keyboardFocused: view.gridNavigation.focused && view.cc.contentFocusIndex === 1
                enabled: !UpdatesService.openingTerminal
                onClicked: UpdatesService.upgrade()
            }
        }

        Label {
            width: parent.width
            text: UpdatesService.terminalError === "tools"
                ? I18n.t("Для полного обновления нужны pacman и sudo.", "A full upgrade requires pacman and sudo.")
                : UpdatesService.terminalError === "terminal"
                    ? I18n.t("Терминал не найден. Запустите sudo pacman -Syu в своём терминале.",
                             "No supported terminal found. Run sudo pacman -Syu in your terminal.")
                    : I18n.t("Полное обновление: sudo pacman -Syu. Запуск нужно подтвердить в терминале.",
                             "Full upgrade: sudo pacman -Syu. Confirm in the terminal to start.")
            color: UpdatesService.terminalError ? Theme.orange : Theme.fgMuted
            font.pixelSize: Math.round(11 * FontConfig.scale)
        }

        Label {
            width: parent.width
            visible: UpdatesService.hasUpdates
            text: UpdatesService.errorText
                ? I18n.t("Последний успешный список", "Last successful package list")
                : I18n.t("Установлено → доступно", "Installed → available")
            font.bold: true
        }
    }

    delegate: Rectangle {
        id: pkg
        required property int index
        required property var modelData
        readonly property bool focusedRow: view.gridNavigation.isFocused(view, index)
        width: view.width
        height: packageLabels.implicitHeight + 12
        radius: Theme.tileRadius
        color: Theme.glassEnabled ? Theme.chipFill : Theme.bg
        border.color: focusedRow ? Theme.accent : Theme.chipFillHover
        border.width: focusedRow ? Theme.focusWidth : 1
        Accessible.role: Accessible.ListItem
        Accessible.name: modelData.name
        Accessible.description: versions.text

        Column {
            id: packageLabels
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 10
            spacing: 1

            Label {
                width: parent.width
                text: pkg.modelData.name
                font.bold: true
            }
            Label {
                id: versions
                width: parent.width
                text: pkg.modelData.installed + "  →  " + pkg.modelData.available
                color: Theme.fgMuted
                font.pixelSize: Math.round(11 * FontConfig.scale)
            }
        }
    }
}
