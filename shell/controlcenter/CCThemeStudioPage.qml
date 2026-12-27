pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."

Item {
    id: studio
    property var cc: null
    readonly property bool selected: !!cc && cc.visible && cc.currentPage === "studio"
    property bool composing: false
    readonly property var styleChoices: [
        { id: "glass", label: I18n.t("Стекло", "Glass"), icon: "󰂵" },
        { id: "classic", label: I18n.t("Классика", "Classic"), icon: "󰘔" },
        { id: "material", label: "Material UI", icon: "󰸉" }
    ]
    readonly property string paletteChoice: Theme.studioDraft?.preset?.id ?? ""
    readonly property bool dirty: Theme.studioDraft !== null
    readonly property string savedStyle: Theme.uiStyle
    readonly property string savedPalette: cc.colorPresetVariant(cc.colorPresetById(cc.activeColorPreset), cc.colorMode)?.name
        || I18n.t("Текущая палитра", "Current palette")
    function styleName(id) { return styleChoices.find(row => row.id === id)?.label || id }
    function describe(style, palette, font, scale) {
        return [styleName(style), palette, FontConfig.metaFor(font)?.label || font, Math.round(scale * 100) + "%"].join(" · ")
    }
    readonly property string savedLook: describe(savedStyle, savedPalette, FontConfig.savedFamily, FontConfig.savedScale)
    readonly property string previewLook: describe(Theme.renderStyle, Theme.studioDraft?.preset?.name || savedPalette, FontConfig.family, FontConfig.scale)
    function cancelInteraction() {
        // Escape has the same draft-only behavior as Settings, but returns
        // to the primary shelf instead of leaving duplicated controls open.
        if (!dirty || cc.studioPending) return false
        composing = false
        cc.discardStudioPreview()
        return true
    }
    readonly property var actions: [presetsTile, cancelTile, applyTile]
    readonly property var composeActions: [composeTile]
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: studio
        viewport: editor
        groups: [savedGrid, studio.composeActions].concat(studio.composing
            ? [styleGrid, paletteGrid, fontGrid, scaleGrid, studio.actions] : [studio.actions])
    }
    onSelectedChanged: {
        if (selected) Qt.callLater(studio.ensureRecipes)
        else composing = false
    }
    Component.onCompleted: if (selected) Qt.callLater(studio.ensureRecipes)

    anchors.fill: parent
    clip: true

    component StudioText: Text {
        width: parent.width
        wrapMode: Text.WordWrap
        color: studio.cc.labelInk
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
    }

    // The existing dialog owns the safe recipe helper and catalog. The page
    // displays that catalog directly instead of hiding every saved look in a popup.
    readonly property var recipes: recipeLoader.item
    function openRecipes() { if (recipes) recipes.open() }
    function ensureRecipes() {
        if (!selected) return
        if (recipes) recipes.refresh()
        else recipeLoader.setSource("StudioPresetDialog.qml", { cc: studio.cc, inlineShelf: true })
    }
    Loader {
        id: recipeLoader
        onLoaded: if (studio.selected) Qt.callLater(() => studio.recipes?.refresh())
    }
    function presetSummary(entry) {
        const preset = entry.preset
        if (!preset) return I18n.t("Не удалось прочитать файл", "Could not read this file")
        const palette = cc.studioPalettes.find(p => p.id === preset.palette)?.name
            || I18n.t("Цвета без изменений", "Keep current colors")
        return describe(preset.style, palette, preset.font, preset.scale)
    }


    Flickable {
        id: editor
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: footer.top
        anchors.bottomMargin: 8
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: content.implicitHeight

        Column {
            id: content
            width: studio.width
            spacing: 12

            Rectangle {
                width: parent.width
                implicitHeight: introduction.implicitHeight + 24
                radius: Theme.tileRadius
                color: studio.cc.groupFill

                GridLayout {
                    id: introduction
                    x: 12; y: 12
                    width: parent.width - 24
                    columns: look.visible && width >= 340 * FontConfig.scale ? 2 : 1
                    columnSpacing: 14; rowSpacing: 12

                    Column {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 250
                        Layout.minimumWidth: 0
                        spacing: 5
                        StudioText {
                            text: studio.dirty ? I18n.t("Новая тема · предпросмотр", "Theme preview")
                                : I18n.t("Текущая тема", "Current theme")
                            font.bold: true
                            font.pixelSize: Math.round(18 * FontConfig.scale)
                        }
                        StudioText {
                            text: studio.dirty
                                ? I18n.t("Проверьте оформление в оболочке. «Применить» сохранит его, «Отмена» вернёт прежнее.",
                                         "Try it in the shell. Apply keeps this look; Cancel restores the previous one.")
                                : I18n.t("Выберите тему для примерки. Обои, раскладка и приложения не меняются.",
                                         "Choose a theme to preview. Wallpaper, layout and apps remain unchanged.")
                            color: studio.cc.detailInk
                        }
                        StudioText {
                            visible: !studio.dirty && !AutomationService.style
                            text: studio.savedLook
                        }
                    }
                    StudioLookPreview {
                        id: look
                        visible: studio.dirty || studio.composing
                        Layout.fillWidth: true
                        Layout.preferredWidth: 210
                        Layout.minimumWidth: 0
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 4
                visible: studio.dirty || !!AutomationService.style || !!studio.cc.studioPending || studio.cc.studioSaveFailed
                StudioText {
                    visible: studio.dirty || !!AutomationService.style
                    text: I18n.t("Сохранено: ", "Saved: ") + studio.savedLook
                    color: studio.cc.detailInk
                }
                StudioText {
                    visible: studio.dirty || !!AutomationService.style
                    text: (studio.dirty ? I18n.t("Черновик: ", "Draft: ")
                        : I18n.t("Сейчас по сценарию: ", "Active by rule: ")) + studio.previewLook
                    font.bold: true
                }
                StudioText {
                    visible: studio.cc.studioPending || studio.cc.studioSaveFailed
                    text: studio.cc.studioPending ? I18n.t("Сохраняем тему…", "Saving theme…")
                        : I18n.t("Палитра не сохранилась. Повторите попытку или отмените изменения.",
                                 "The palette was not saved. Retry or cancel your changes.")
                    color: studio.cc.studioSaveFailed ? Theme.readableInk(Theme.red, Theme.bg) : studio.cc.detailInk
                }
            }

            StudioText {
                text: I18n.t("Сохранённые темы", "Saved themes")
                font.bold: true
            }

            StudioText {
                visible: !savedGrid.count
                text: studio.recipes?.busy
                    ? I18n.t("Читаем темы…", "Loading themes…")
                    : I18n.t("Тем пока нет. Сохраните текущую или соберите своё сочетание ниже.",
                             "No saved themes yet. Save the current look or compose one below.")
                color: studio.cc.detailInk
            }
            StudioText {
                visible: !!studio.recipes?.error && !studio.recipes?.visible
                text: studio.recipes?.message || ""
                color: Theme.readableInk(Theme.red, Theme.bg)
            }

            CCTileGrid {
                id: savedGrid
                objectName: "saved-theme-grid"
                width: parent.width
                visible: count > 0
                minTileWidth: Math.round(170 * FontConfig.scale)
                tileHeight: Math.max(70, Math.round(72 * FontConfig.scale))
                maxColumns: 2
                model: studio.recipes?.entries || []
                tileDelegate: CCTile {
                    required property var modelData
                    required property int index
                    objectName: "saved-theme-" + modelData.name
                    Layout.minimumWidth: 0
                    Layout.fillWidth: true
                    Layout.preferredWidth: Math.floor(savedGrid.tileWidth)
                    Layout.preferredHeight: savedGrid.tileHeight
                    enabled: studio.cc.studioEditable && !studio.recipes?.busy
                    keyboardFocused: studio.gridNavigation.isFocused(savedGrid, index)
                    text: modelData.name
                    subtext: studio.presetSummary(modelData)
                    subtextMaximumLineCount: 2
                    Accessible.description: subtext + ". " + I18n.t("Примерить", "Preview")
                    onClicked: studio.recipes.run("load", [modelData.name])
                }
            }

            CCAction {
                id: composeTile
                kind: studio.composing ? CCAction.Secondary : CCAction.Primary
                objectName: "theme-compose"
                width: parent.width
                height: Math.max(44, Math.round(42 * FontConfig.scale))
                enabled: studio.cc.studioEditable && !(studio.recipes?.busy && studio.recipes?.operation === "load")
                keyboardFocused: studio.gridNavigation.isFocused(studio.composeActions, 0)
                text: studio.composing ? I18n.t("Свернуть редактор", "Hide editor")
                    : I18n.t("Собрать свою тему…", "Compose a theme…")
                Accessible.checkable: true
                Accessible.checked: studio.composing
                onClicked: {
                    studio.composing = !studio.composing
                    if (studio.composing) Qt.callLater(studio.gridNavigation.reveal)
                }
            }

            Column {
                width: parent.width
                spacing: 12
                visible: studio.composing

                StudioText {
                    text: I18n.t("Стиль панелей", "Panel style")
                    font.bold: true
                }

                CCTileGrid {
                    id: styleGrid
                    width: parent.width
                    minTileWidth: Math.round(110 * FontConfig.scale)
                    maxColumns: 3
                    tileHeight: Math.ceil(80 * FontConfig.scale)
                    model: studio.styleChoices
                    tileDelegate: CCAction {
                        id: parentTile
                        kind: CCAction.Preview
                        required property var modelData
                        required property int index
                        Layout.minimumWidth: 0
                        Layout.fillWidth: true
                        Layout.preferredWidth: Math.floor(styleGrid.tileWidth)
                        Layout.preferredHeight: styleGrid.tileHeight
                        enabled: studio.cc.studioEditable
                        keyboardFocused: studio.gridNavigation.isFocused(styleGrid, index)
                        active: Theme.renderStyle === modelData.id
                        text: modelData.label
                        iconDelegate: CCStylePreview { styleId: parentTile.modelData.id }
                        onClicked: studio.cc.stageStudioPreview({ style: modelData.id })
                    }
                }

                StudioText {
                    text: I18n.t("Цветовая палитра", "Color palette")
                    font.bold: true
                }

                CCTileGrid {
                    id: paletteGrid
                    width: parent.width
                    minTileWidth: Math.round(110 * FontConfig.scale)
                    maxColumns: 3
                    tileHeight: Math.max(46, Math.round(48 * FontConfig.scale))
                    model: [{ id: "", name: I18n.t("Сохранённая", "Saved palette"), palette: Theme.matugenColors }].concat(studio.cc.studioPalettes)
                    tileDelegate: CCTile {
                        required property var modelData
                        required property int index
                        Layout.minimumWidth: 0
                        Layout.fillWidth: true
                        Layout.preferredWidth: Math.floor(paletteGrid.tileWidth)
                        Layout.preferredHeight: paletteGrid.tileHeight
                        enabled: studio.cc.studioEditable
                        keyboardFocused: studio.gridNavigation.isFocused(paletteGrid, index)
                        id: paletteTile
                        active: studio.paletteChoice === modelData.id
                        text: modelData.name
                        iconDelegate: Component {
                            Row {
                                spacing: 3
                                Repeater {
                                    model: ["surface", "accent2", "accent"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: Math.round(14 * FontConfig.scale)
                                        height: Math.round(7 * FontConfig.scale)
                                        radius: height / 2
                                        color: paletteTile.modelData.palette?.[modelData] || Theme.fallbackColors[modelData]
                                        border.width: 1
                                        border.color: Qt.rgba(paletteTile.ink.r, paletteTile.ink.g, paletteTile.ink.b, 0.3)
                                    }
                                }
                            }
                        }
                        onClicked: studio.cc.stageStudioPreview({ presetId: modelData.id })
                    }
                }

                StudioText {
                    text: I18n.t("Цвета из обоев выбираются в разделе «Цвета».",
                                 "Select wallpaper colors in Colors.")
                    color: studio.cc.detailInk
                }

                StudioText {
                    text: I18n.t("Шрифт интерфейса", "Interface font")
                    font.bold: true
                }

                CCTileGrid {
                    id: fontGrid
                    width: parent.width
                    minTileWidth: Math.round(110 * FontConfig.scale)
                    maxColumns: 3
                    tileHeight: Math.max(42, Math.round(50 * FontConfig.scale))
                    model: FontConfig.availableFonts
                    tileDelegate: CCTile {
                        required property var modelData
                        required property int index
                        Layout.minimumWidth: 0
                        Layout.fillWidth: true
                        Layout.preferredWidth: Math.floor(fontGrid.tileWidth)
                        Layout.preferredHeight: fontGrid.tileHeight
                        enabled: studio.cc.studioEditable
                        keyboardFocused: studio.gridNavigation.isFocused(fontGrid, index)
                        active: FontConfig.family === modelData.family
                        text: modelData.label
                        onClicked: studio.cc.stageStudioPreview({ font: modelData.family })
                    }
                }

                StudioText {
                    text: I18n.t("Масштаб интерфейса", "Interface scale")
                    font.bold: true
                }

                CCChoiceGrid {
                    id: scaleGrid
                    width: parent.width
                    minTileWidth: Math.round(70 * FontConfig.scale)
                    maxColumns: 5
                    tileHeight: Math.max(42, Math.round(44 * FontConfig.scale))
                    model: [0.85, 1, 1.15, 1.3, 1.5]
                    tileDelegate: CCAction {
                        kind: CCAction.Choice
                        required property real modelData
                        required property int index
                        Layout.minimumWidth: 0
                        Layout.fillWidth: true
                        Layout.preferredWidth: Math.floor(scaleGrid.tileWidth)
                        Layout.preferredHeight: scaleGrid.tileHeight
                        enabled: studio.cc.studioEditable
                        keyboardFocused: studio.gridNavigation.isFocused(scaleGrid, index)
                        active: Math.abs(FontConfig.scale - modelData) < 0.001
                        text: Math.round(modelData * 100) + "%"
                        onClicked: studio.cc.stageStudioPreview({ fontScale: modelData })
                    }
                }
            }
        }
    }

    RowLayout {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.max(42, Math.round(42 * FontConfig.scale))
        spacing: 8

        CCTile {
            id: presetsTile
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(42, Math.round(42 * FontConfig.scale))
            enabled: studio.cc.studioEditable && !!studio.recipes && !studio.recipes.busy
            keyboardFocused: studio.gridNavigation.isFocused(studio.actions, 0)
            objectName: "theme-save-import"
            text: I18n.t("Сохранить / импорт", "Save / import")
            onClicked: studio.openRecipes()
        }

        CCAction {
            id: cancelTile
            kind: CCAction.Link
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(42, Math.round(42 * FontConfig.scale))
            enabled: studio.dirty && studio.cc.studioEditable && !studio.recipes?.busy
            opacity: enabled ? 1 : 0.6
            keyboardFocused: studio.gridNavigation.isFocused(studio.actions, 1)
            text: I18n.t("Отмена", "Cancel")
            onClicked: {
                studio.composing = false
                studio.cc.discardStudioPreview()
            }
        }

        CCAction {
            id: applyTile
            kind: CCAction.Primary
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(42, Math.round(42 * FontConfig.scale))
            enabled: studio.dirty && studio.cc.studioEditable && !studio.recipes?.busy
            opacity: enabled ? 1 : 0.6
            active: enabled
            keyboardFocused: studio.gridNavigation.isFocused(studio.actions, 2)
            text: I18n.t("Применить", "Apply")
            onClicked: studio.cc.applyStudioPreview()
        }
    }
}
