pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."

Flickable {
    id: studio
    property var cc: null
    readonly property var styleChoices: [
        { id: "glass", label: I18n.t("Стекло", "Glass"), icon: "󰂵" },
        { id: "classic", label: I18n.t("Классика", "Classic"), icon: "󰘔" },
        { id: "material", label: "Material UI", icon: "󰸉" }
    ]
    readonly property string paletteChoice: Theme.studioDraft?.preset?.id ?? ""
    readonly property bool dirty: Theme.studioDraft !== null
    readonly property var actions: [presetsTile, cancelTile, applyTile]
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: studio
        groups: [styleGrid, paletteGrid, fontGrid, scaleGrid, studio.actions]
    }

    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: content.implicitHeight

    component StudioText: Text {
        width: parent.width
        wrapMode: Text.WordWrap
        color: studio.cc.labelInk
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
    }

    readonly property var recipes: recipeLoader.item
    function openRecipes() {
        if (recipeLoader.item) recipeLoader.item.open()
        else recipeLoader.setSource("StudioPresetDialog.qml", { cc: studio.cc })
    }
    Loader {
        id: recipeLoader
        onLoaded: if (studio.cc.studioEditable) item.open()
    }

    Column {
        id: content
        width: studio.width
        spacing: 12

        Rectangle {
            width: parent.width
            implicitHeight: summary.implicitHeight + 24
            radius: Theme.tileRadius
            color: studio.cc.groupFill

            Column {
                id: summary
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                StudioText {
                    text: studio.cc.studioPending ? I18n.t("Применяем оформление…", "Applying appearance…")
                        : studio.dirty ? I18n.t("Предпросмотр · не сохранено", "Preview · not saved")
                        : I18n.t("Примерьте оформление", "Try an appearance")
                    font.bold: true
                    font.pixelSize: Math.round(15 * FontConfig.scale)
                }
                StudioText {
                    text: I18n.t("Панели меняются сразу. Настройки сохраняются только после «Применить».",
                                 "Panels update immediately. Nothing is saved until you choose Apply.")
                    color: studio.cc.detailInk
                }

                RowLayout {
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: [Theme.bg, Theme.surface, Theme.surface1, Theme.fg, Theme.accent]
                        delegate: Rectangle {
                            required property color modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(10 * FontConfig.scale)
                            radius: height / 2
                            color: modelData
                            border.color: Theme.overlay
                        }
                    }
                }

                StudioText {
                    visible: studio.cc.studioSaveFailed
                    text: I18n.t("Не удалось сохранить палитру. Можно повторить или отменить предпросмотр.",
                                 "Could not save the palette. Retry or cancel the preview.")
                    color: Theme.red
                }
            }
        }

        StudioText {
            text: I18n.t("Стиль интерфейса", "Interface style")
            font.bold: true
        }

        CCTileGrid {
            id: styleGrid
            width: parent.width
            minTileWidth: Math.round(110 * FontConfig.scale)
            maxColumns: 3
            tileHeight: Math.max(48, Math.round(54 * FontConfig.scale))
            model: studio.styleChoices
            tileDelegate: CCTile {
                required property var modelData
                required property int index
                Layout.preferredWidth: styleGrid.tileWidth
                Layout.preferredHeight: styleGrid.tileHeight
                enabled: studio.cc.studioEditable
                keyboardFocused: studio.gridNavigation.isFocused(styleGrid, index)
                active: Theme.renderStyle === modelData.id
                text: modelData.label
                icon: modelData.icon
                onClicked: studio.cc.stageStudioPreview({ style: modelData.id })
            }
        }

        StudioText {
            text: I18n.t("Готовые палитры", "Built-in palettes")
            font.bold: true
        }

        CCTileGrid {
            id: paletteGrid
            width: parent.width
            minTileWidth: Math.round(110 * FontConfig.scale)
            maxColumns: 3
            tileHeight: Math.max(42, Math.round(46 * FontConfig.scale))
            model: [{ id: "", name: I18n.t("Текущая", "Current") }].concat(studio.cc.studioPalettes)
            tileDelegate: CCTile {
                required property var modelData
                required property int index
                Layout.preferredWidth: paletteGrid.tileWidth
                Layout.preferredHeight: paletteGrid.tileHeight
                enabled: studio.cc.studioEditable
                keyboardFocused: studio.gridNavigation.isFocused(paletteGrid, index)
                active: studio.paletteChoice === modelData.id
                text: modelData.name
                onClicked: studio.cc.stageStudioPreview({ presetId: modelData.id })
            }
        }

        StudioText {
            text: I18n.t("Цвета от обоев, остальные пресеты и импорт доступны в «Цветах».",
                         "Wallpaper colors, other presets and import are available in Colors.")
            color: studio.cc.detailInk
        }

        StudioText {
            text: I18n.t("Шрифт интерфейса", "Interface font") + " · Aa Бб 0123"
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
                Layout.preferredWidth: fontGrid.tileWidth
                Layout.preferredHeight: fontGrid.tileHeight
                enabled: studio.cc.studioEditable
                keyboardFocused: studio.gridNavigation.isFocused(fontGrid, index)
                active: FontConfig.family === modelData.family
                text: modelData.label
                onClicked: studio.cc.stageStudioPreview({ font: modelData.family })
            }
        }

        StudioText {
            text: I18n.t("Масштаб интерфейса", "Interface scale") + " · " + Math.round(FontConfig.scale * 100) + "%"
            font.bold: true
        }

        CCTileGrid {
            id: scaleGrid
            width: parent.width
            minTileWidth: Math.round(70 * FontConfig.scale)
            maxColumns: 5
            tileHeight: Math.max(42, Math.round(44 * FontConfig.scale))
            model: [0.85, 1, 1.15, 1.3, 1.5]
            tileDelegate: CCTile {
                required property real modelData
                required property int index
                Layout.preferredWidth: scaleGrid.tileWidth
                Layout.preferredHeight: scaleGrid.tileHeight
                enabled: studio.cc.studioEditable
                keyboardFocused: studio.gridNavigation.isFocused(scaleGrid, index)
                active: Math.abs(FontConfig.scale - modelData) < 0.001
                text: Math.round(modelData * 100) + "%"
                onClicked: studio.cc.stageStudioPreview({ fontScale: modelData })
            }
        }

        RowLayout {
            width: parent.width
            spacing: 8

            CCTile {
                id: presetsTile
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(42, Math.round(42 * FontConfig.scale))
                enabled: studio.cc.studioEditable
                keyboardFocused: studio.gridNavigation.isFocused(studio.actions, 0)
                text: I18n.t("Мои пресеты", "My presets")
                onClicked: studio.openRecipes()
            }

            CCTile {
                id: cancelTile
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(42, Math.round(42 * FontConfig.scale))
                enabled: studio.dirty && studio.cc.studioEditable
                opacity: enabled ? 1 : 0.6
                keyboardFocused: studio.gridNavigation.isFocused(studio.actions, 1)
                text: I18n.t("Отмена", "Cancel")
                onClicked: studio.cc.discardStudioPreview()
            }

            CCTile {
                id: applyTile
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(42, Math.round(42 * FontConfig.scale))
                enabled: studio.dirty && studio.cc.studioEditable
                opacity: enabled ? 1 : 0.6
                active: enabled
                keyboardFocused: studio.gridNavigation.isFocused(studio.actions, 2)
                text: I18n.t("Применить", "Apply")
                onClicked: studio.cc.applyStudioPreview()
            }
        }
    }
}
