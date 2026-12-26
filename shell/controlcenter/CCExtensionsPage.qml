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
            text: I18n.t("Ярлыки открывают страницы настроек. Виджеты показывают текст или данные из перечисленных источников. Код расширений не загружается.",
                         "Shortcuts open settings pages. Widgets display text or values from the listed sources. No extension code is loaded.")
        }
        Label {
            text: I18n.t("Папка для .json: ", "Folder for .json files: ") + ExtensionService.directoryLabel
            color: extensionsPage.cc?.detailInk ?? Theme.fgMuted
        }
        CCAction {
            id: rescan
            kind: CCAction.Link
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
                    if (!toggle.visible || !toggle.enabled) return false
                    return ExtensionService.setEnabled(modelData.id, modelData.digest, !modelData.enabled)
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
                        text: (card.modelData.capabilities || []).map(c => c === "widget.display"
                              ? I18n.t("Показ виджетов", "Display widgets") + " · " + c
                              : I18n.t("Ярлыки в лаунчере", "Launcher shortcuts") + " · " + c).join("\n")
                    }
                    Label {
                        visible: !card.modelData.error && card.modelData.aliases.length > 0
                        text: card.modelData.aliases.map(alias => alias.title + " → " + alias.page).join("\n")
                        color: extensionsPage.cc?.detailInk ?? Theme.fgMuted
                    }
                    Label {
                        visible: !card.modelData.error && card.modelData.widgets.length > 0
                        text: (card.modelData.widgets || []).map(w => {
                            const where = w.placement === "desktop-left" ? I18n.t("рабочий стол слева", "desktop left")
                                : w.placement === "desktop-right" ? I18n.t("рабочий стол справа", "desktop right")
                                : I18n.t("Виджеты", "Widgets")
                            return w.label + " · " + where + " · " + (w.source || w.text || w.icon)
                        }).join("\n")
                        color: extensionsPage.cc?.detailInk ?? Theme.fgMuted
                    }
                    Label {
                        visible: card.modelData.changed === true
                        text: I18n.t("Манифест или разрешение изменились. Расширение отключено до подтверждения.",
                                     "Manifest or grant changed. The extension stays off until approved again.")
                    }
                    CCAction {
                        id: toggle
                        kind: CCAction.Toggle
                        visible: !card.modelData.error
                        enabled: visible && !ExtensionService.busy && !ExtensionService.disabled
                        width: parent.width
                        height: Math.round(42 * FontConfig.scale)
                        active: card.modelData.enabled === true
                        keyboardFocused: extensionsPage.gridNavigation.isFocused(cards, card.index)
                        text: active ? I18n.t("Включено · Отключить", "Enabled · Disable")
                                     : I18n.t("Разрешить расширение", "Allow extension")
                        onClicked: card.activate()
                    }
                }
            }
        }
    }
}
