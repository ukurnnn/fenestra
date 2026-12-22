pragma ComponentBehavior: Bound
import QtQuick
import ".."

Flickable {
    id: extensionsPage
    required property var cc
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: extensionsPage
        groups: [[rescan], cards]
    }
    readonly property bool selected: !!cc && cc.visible && cc.currentPage === "extensions"
    onSelectedChanged: if (selected) ExtensionService.ensureLoaded()
    Component.onCompleted: if (selected) ExtensionService.ensureLoaded()
    anchors.fill: parent
    contentWidth: width
    contentHeight: body.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    component Label: Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: extensionsPage.cc?.labelInk ?? Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
    }

    Column {
        id: body
        width: extensionsPage.width
        spacing: 10
        bottomPadding: 16

        Label {
            text: I18n.t("Локальные расширения", "Local extensions")
            font.bold: true
            font.pixelSize: Math.round(16 * FontConfig.scale)
        }
        Label {
            text: I18n.t("Расширения v1 добавляют ярлыки в лаунчер. Ярлык только открывает страницу настроек. Код не загружается.",
                         "Version 1 extensions add launcher shortcuts. A shortcut only opens a settings page. No extension code is loaded.")
        }
        Label {
            text: I18n.t("Папка для .json: ", "Folder for .json files: ") + ExtensionService.directoryLabel
            color: extensionsPage.cc?.detailInk ?? Theme.fgMuted
        }
        CCTile {
            id: rescan
            width: parent.width
            height: Math.round(42 * FontConfig.scale)
            text: ExtensionService.busy ? I18n.t("Проверка…", "Scanning…") : I18n.t("Перечитать манифесты", "Rescan manifests")
            enabled: !ExtensionService.busy && !ExtensionService.disabled
            keyboardFocused: extensionsPage.gridNavigation.focused && extensionsPage.cc.contentFocusIndex === 0
            onClicked: ExtensionService.refresh()
        }
        Label {
            visible: text !== ""
            text: ExtensionService.disabled ? I18n.t("Расширения отключены: FENESTRA_NO_EXTENSIONS=1.", "Extensions disabled: FENESTRA_NO_EXTENSIONS=1.")
                  : [ExtensionService.error].concat(ExtensionService.warnings).filter(x => x).map(x => ExtensionService.message(x)).join("\n")
        }
        Label {
            visible: !ExtensionService.disabled && ExtensionService.loaded && !ExtensionService.entries.length
            text: I18n.t("Расширений не найдено. Поместите манифест в указанную папку, затем перечитайте список.",
                         "No extensions found. Place a manifest in the folder above, then rescan.")
        }

        Repeater {
            id: cards
            model: ExtensionService.entries
            delegate: Rectangle {
                id: card
                required property var modelData
                required property int index
                width: body.width
                height: details.implicitHeight + 20
                radius: Theme.tileRadius
                color: Theme.chipFill
                border.width: extensionsPage.gridNavigation.isFocused(cards, index) ? Theme.focusWidth : 1
                border.color: extensionsPage.gridNavigation.isFocused(cards, index) ? Theme.accent : Theme.chipFillHover

                // Shared mouse, keyboard and accessibility activation path.
                function activate() {
                    if (toggle.visible && toggle.enabled)
                        ExtensionService.setEnabled(modelData.id, modelData.digest, !modelData.enabled)
                }
                Column {
                    id: details
                    anchors.centerIn: parent
                    width: parent.width - 22
                    spacing: 5
                    Label {
                        text: (card.modelData.name || I18n.t("Неизвестный .json", "Unknown .json")) + "  ·  "
                              + (card.modelData.origin === "bundled" ? I18n.t("В комплекте", "Bundled") : I18n.t("Локальное", "Local"))
                        font.bold: true
                    }
                    Label {
                        visible: text !== ""
                        text: card.modelData.error ? I18n.t("Пропущено: ", "Skipped: ") + ExtensionService.message(card.modelData.error)
                                                  : card.modelData.description
                    }
                    Label {
                        visible: !card.modelData.error
                        text: I18n.t("Разрешение: ярлыки в лаунчере", "Permission: launcher shortcuts") + " · launcher.alias"
                    }
                    Label {
                        visible: !card.modelData.error
                        text: card.modelData.aliases.map(alias => alias.title + " → " + alias.page).join("\n")
                        color: extensionsPage.cc?.detailInk ?? Theme.fgMuted
                    }
                    Label {
                        visible: card.modelData.changed === true
                        text: I18n.t("Манифест или разрешение изменились. Ярлыки отключены до подтверждения.",
                                     "Manifest or grant changed. Shortcuts stay off until approved again.")
                    }
                    CCTile {
                        id: toggle
                        visible: !card.modelData.error
                        enabled: visible && !ExtensionService.busy && !ExtensionService.disabled
                        width: parent.width
                        height: Math.round(42 * FontConfig.scale)
                        active: card.modelData.enabled === true
                        keyboardFocused: extensionsPage.gridNavigation.isFocused(cards, card.index)
                        text: active ? I18n.t("Ярлыки включены · Отключить", "Shortcuts enabled · Disable")
                                     : I18n.t("Разрешить эти ярлыки", "Allow these shortcuts")
                        onClicked: card.activate()
                    }
                }
            }
        }
    }
}
