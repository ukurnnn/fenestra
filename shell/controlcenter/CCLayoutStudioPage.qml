pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: studio
    property var cc: null
    property string previewOutput: ""
    readonly property var previewScreen: Quickshell.screens.find(s => s.name === previewOutput) ?? BarConfig.placement.screen
    property string selectedModule: "clock"
    readonly property var sides: [
        { id: "left", label: BarConfig.sectionLabel("left") },
        { id: "center", label: I18n.t("Центр", "Center") },
        { id: "right", label: BarConfig.sectionLabel("right") }
    ]
    readonly property var modules: BarConfig.moduleOrder.left.concat(
        BarConfig.moduleOrder.center, BarConfig.moduleOrder.right)
    readonly property string selectedSection: sides.find(
        side => BarConfig.moduleOrder[side.id].includes(selectedModule))?.id ?? ""
    readonly property var sectionModules: BarConfig.moduleOrder[selectedSection] ?? []
    readonly property int moduleIndex: sectionModules.indexOf(selectedModule)
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: studio
        groups: [previewGrid, quickGrid, moduleGrid, orderGrid, editors]
    }

    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: body.implicitHeight

    component StudioText: Text {
        width: parent.width
        wrapMode: Text.WordWrap
        color: studio.cc.labelInk
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
    }

    Column {
        id: body
        width: studio.width
        spacing: 12
        bottomPadding: 16

        StudioText {
            text: I18n.t("Рабочий стол · схема: ", "Desktop layout · diagram: ") + (studio.previewScreen?.name || "—")
            font.bold: true
        }

        CCTileGrid {
            id: previewGrid
            visible: count > 0
            width: parent.width
            minTileWidth: Math.round(120 * FontConfig.scale)
            maxColumns: 4
            tileHeight: Math.round(52 * FontConfig.scale)
            model: Quickshell.screens.length > 1 ? Quickshell.screens.map(s => s.name) : []
            tileDelegate: CCTile {
                required property string modelData
                required property int index
                Layout.preferredWidth: previewGrid.tileWidth
                Layout.preferredHeight: previewGrid.tileHeight
                text: modelData
                subtext: I18n.t("Смотреть схему", "Preview layout")
                active: studio.previewScreen?.name === modelData
                keyboardFocused: studio.gridNavigation.isFocused(previewGrid, index)
                onClicked: { studio.previewOutput = modelData; studio.contentY = 0 }
            }
        }

        Rectangle {
            id: diagram
            width: parent.width
            height: Math.max(140, Math.round(150 * FontConfig.scale))
            radius: Theme.tileRadius
            color: Theme.glassPanelStrong
            border.color: Theme.glassBorderStrong
            clip: true
            readonly property bool verticalDock: DockConfig.effectivePosition === "left" || DockConfig.effectivePosition === "right"

            GridLayout {
                id: previewBar
                visible: !!BarConfig.edgeOn(studio.previewScreen)
                columns: BarConfig.vertical ? 1 : 3
                rows: BarConfig.vertical ? 3 : 1
                readonly property int inset: BarConfig.style === "full" ? 0 : 7
                x: BarConfig.vertical ? (previewBar.visible && BarConfig.effectivePosition === "left" ? inset : diagram.width - width - inset) : (diagram.width - width) / 2
                y: BarConfig.vertical ? (diagram.height - height) / 2 : (previewBar.visible && BarConfig.effectivePosition === "bottom" ? diagram.height - height - inset : inset)
                width: BarConfig.vertical ? 28 : BarConfig.style === "full" ? diagram.width
                    : BarConfig.style === "dynamic" ? diagram.width * 0.80 : diagram.width - 16
                height: BarConfig.vertical ? (BarConfig.style === "full" ? diagram.height : BarConfig.style === "dynamic" ? diagram.height * 0.80 : diagram.height - 14) : 28
                rowSpacing: BarConfig.style === "islands" ? 4 : 0
                columnSpacing: rowSpacing

                Repeater {
                    model: studio.sides
                    delegate: Rectangle {
                        id: group
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        Layout.preferredHeight: 1
                        radius: BarConfig.style === "islands" ? 8 : 0
                        color: Theme.chipFill
                        clip: true

                        Text {
                            anchors.centerIn: parent
                            width: Math.max(0, parent.width - 6)
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: BarConfig.visualOrder(group.modelData.id)
                                .map(id => BarConfig.moduleMeta[id].icon).join(BarConfig.vertical ? "\n" : "  ") || "·"
                            color: studio.cc.labelInk
                            font.family: FontConfig.family
                            font.pixelSize: BarConfig.vertical ? 9 : BarConfig.compact ? 11 : 13
                        }
                    }
                }
            }

            Repeater {
                model: [
                    { screen: studio.cc?.clockWidgetScreen ?? Quickshell.screens[0], visible: WidgetConfig.clocksEnabled, x: WidgetConfig.clockX, y: WidgetConfig.clockY, icon: "󰥔" },
                    { screen: studio.cc?.statsWidgetScreen ?? Quickshell.screens[0], visible: WidgetConfig.statsEnabled, x: WidgetConfig.statsX, y: WidgetConfig.statsY, icon: "󰍛" }
                ]
                delegate: Rectangle {
                    id: widget
                    required property var modelData
                    visible: modelData.visible && studio.previewScreen === modelData.screen
                    x: 8 + (diagram.width - width - 16) * Math.max(0, Math.min(1, modelData.x))
                    y: 40 + (diagram.height - height - 65) * Math.max(0, Math.min(1, modelData.y))
                    width: 48
                    height: 32
                    radius: 8
                    color: Theme.chipFillHover

                    Text {
                        anchors.centerIn: parent
                        text: widget.modelData.icon
                        color: studio.cc.labelInk
                        font.family: FontConfig.family
                        font.pixelSize: 15
                    }
                }
            }

            Rectangle {
                id: dockPreview
                visible: !!DockConfig.edgeOn(studio.previewScreen)
                width: diagram.verticalDock ? 14 : 54
                height: diagram.verticalDock ? 54 : 14
                x: DockConfig.effectivePosition === "left" ? (previewBar.visible && BarConfig.effectivePosition === "left" ? previewBar.x + previewBar.width + 4 : 4) : DockConfig.effectivePosition === "right"
                    ? diagram.width - width - 4 - (previewBar.visible && BarConfig.effectivePosition === "right" ? previewBar.width : 0) : (diagram.width - width) / 2
                y: DockConfig.effectivePosition === "top" ? (previewBar.visible && BarConfig.effectivePosition === "top" ? previewBar.y + previewBar.height + 5 : 5)
                    : DockConfig.effectivePosition === "bottom" ? diagram.height - height - 5 - (previewBar.visible && BarConfig.effectivePosition === "bottom" ? previewBar.height : 0)
                    : (diagram.height - height) / 2
                radius: 6
                color: Theme.chipFillHover

                Grid {
                    anchors.centerIn: parent
                    columns: diagram.verticalDock ? 1 : 3
                    spacing: 4
                    Repeater {
                        model: 3
                        delegate: Rectangle {
                            width: 6
                            height: 6
                            radius: 2
                            color: Theme.accent
                        }
                    }
                }
            }
        }

        StudioText {
            text: I18n.t("Схема показывает порядок модулей, сторону дока и положение виджетов. Изменения применяются сразу.",
                         "The diagram shows module order, dock edge and widget positions. Changes apply immediately.")
            color: studio.cc.detailInk
        }

        CCTileGrid {
            id: quickGrid
            width: parent.width
            minTileWidth: Math.round(104 * FontConfig.scale)
            maxColumns: 3
            tileHeight: Math.round(52 * FontConfig.scale)
            model: [
                { id: "dock", label: I18n.t("Док", "Dock"), enabled: DockConfig.effectiveEnabled },
                { id: "clock", label: I18n.t("Часы", "Clock"), enabled: WidgetConfig.clocksEnabled },
                { id: "stats", label: I18n.t("Мониторинг", "System monitor"), enabled: WidgetConfig.statsEnabled }
            ]

            tileDelegate: CCTile {
                required property var modelData
                required property int index
                Layout.preferredWidth: quickGrid.tileWidth
                Layout.preferredHeight: quickGrid.tileHeight
                keyboardFocused: studio.gridNavigation.isFocused(quickGrid, index)
                text: modelData.label
                active: modelData.enabled
                subtext: modelData.enabled ? I18n.t("Вкл.", "On") : I18n.t("Выкл.", "Off")
                onClicked: {
                    if (modelData.id === "dock") DockConfig.setEnabled(!DockConfig.effectiveEnabled)
                    else if (modelData.id === "clock") WidgetConfig.setClocksEnabled(!WidgetConfig.clocksEnabled)
                    else WidgetConfig.setStatsEnabled(!WidgetConfig.statsEnabled)
                }
            }
        }

        StudioText {
            text: I18n.t("Модули панели", "Bar modules")
            font.bold: true
        }

        CCTileGrid {
            id: moduleGrid
            width: parent.width
            minTileWidth: Math.round(114 * FontConfig.scale)
            maxColumns: 4
            tileHeight: Math.round(42 * FontConfig.scale)
            model: studio.modules

            tileDelegate: CCTile {
                required property string modelData
                required property int index
                Layout.preferredWidth: moduleGrid.tileWidth
                Layout.preferredHeight: moduleGrid.tileHeight
                keyboardFocused: studio.gridNavigation.isFocused(moduleGrid, index)
                text: BarConfig.moduleMeta[modelData].name
                active: studio.selectedModule === modelData
                onClicked: studio.selectedModule = modelData
            }
        }

        StudioText {
            text: studio.selectedSection === "" ? "" : I18n.t("Секция: ", "Section: ")
                + studio.sides.find(side => side.id === studio.selectedSection).label
            color: studio.cc.detailInk
        }

        CCTileGrid {
            id: orderGrid
            width: parent.width
            minTileWidth: Math.round(104 * FontConfig.scale)
            maxColumns: 3
            tileHeight: Math.round(42 * FontConfig.scale)
            model: [
                { id: "previous", label: I18n.t("Раньше", "Earlier"), available: studio.moduleIndex > 0 },
                { id: "next", label: I18n.t("Позже", "Later"), available: studio.moduleIndex >= 0
                    && studio.moduleIndex < studio.sectionModules.length - 1 },
                { id: "visibility", label: BarConfig.isModuleHidden(studio.selectedModule)
                    ? I18n.t("Показать", "Show") : I18n.t("Скрыть", "Hide"), available: studio.moduleIndex >= 0 }
            ].concat(studio.sides.map(side => ({ id: side.id, label: side.label,
                available: studio.moduleIndex >= 0 && studio.selectedSection !== side.id })))

            tileDelegate: CCTile {
                required property var modelData
                required property int index
                Layout.preferredWidth: orderGrid.tileWidth
                Layout.preferredHeight: orderGrid.tileHeight
                keyboardFocused: studio.gridNavigation.isFocused(orderGrid, index)
                enabled: modelData.available
                text: modelData.label
                onClicked: {
                    const id = studio.selectedModule
                    if (modelData.id === "previous") BarConfig.moveModule(id, -1)
                    else if (modelData.id === "next") BarConfig.moveModule(id, 1)
                    else if (modelData.id === "visibility") BarConfig.setModuleHidden(id, !BarConfig.isModuleHidden(id))
                    else BarConfig.moveModuleToSection(id, modelData.id)
                }
            }
        }

        StudioText {
            text: I18n.t("Подробные настройки", "Detailed settings")
            font.bold: true
        }

        CCTileGrid {
            id: editors
            width: parent.width
            minTileWidth: Math.round(104 * FontConfig.scale)
            maxColumns: 3
            tileHeight: Math.round(42 * FontConfig.scale)
            model: [
                { id: "bar", label: I18n.t("Настроить панель", "Edit bar") },
                { id: "dock", label: I18n.t("Настроить док", "Edit dock") },
                { id: "widgets", label: I18n.t("Настроить виджеты", "Edit widgets") }
            ]

            tileDelegate: CCTile {
                required property var modelData
                required property int index
                Layout.preferredWidth: editors.tileWidth
                Layout.preferredHeight: editors.tileHeight
                keyboardFocused: studio.gridNavigation.isFocused(editors, index)
                text: modelData.label
                onClicked: studio.cc.selectPage(modelData.id)
            }
        }
    }
}
