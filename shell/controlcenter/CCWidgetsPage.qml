pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import ".."

Flickable {
    id: pageWidgets
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageWidgets
        groups: [pageWidgets.editActions, clockSize.actions, statsSize.actions, clockStyleGrid, statsModeGrid, clockPosGrid, statsPosGrid, orientationGrid, visibilityGrid]
    }

    anchors.fill: parent
    clip: true
    contentWidth: width
    contentHeight: widgetsCol.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    function isFocused(grid, idx) {
        return pageWidgets.gridNavigation.isFocused(grid, idx)
    }

    readonly property var editActions: [editTile, resetTile]

    component SizeRow: Column {
        id: sizeRow
        required property string label
        required property string which
        readonly property real preferred: which === "clock" ? WidgetConfig.clockScale : WidgetConfig.statsScale
        readonly property var actions: [smaller, larger, resetSize]
        width: parent.width
        spacing: 4
        function commit(n) {
            const value = Math.round(n * 100) / 100
            if (which === "clock") WidgetConfig.setClockScale(value)
            else WidgetConfig.setStatsScale(value)
        }
        Text {
            width: parent.width
            text: sizeRow.label + " · " + Math.round(100 * sizeRow.preferred) + "%"
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round(12 * FontConfig.scale)
        }
        RowLayout {
            width: parent.width
            spacing: 6
            CCTile {
                id: smaller
                Layout.preferredWidth: 42
                Layout.preferredHeight: 40
                text: "−"
                Accessible.name: sizeRow.label + I18n.t(": уменьшить", ": decrease")
                enabled: sizeRow.preferred > 0.7001
                keyboardFocused: pageWidgets.isFocused(sizeRow.actions, 0)
                onClicked: sizeRow.commit(sizeRow.preferred - 0.05)
            }
            Slider {
                // The companion −/+ tiles already provide the same keyboard
                // adjustment. A pointer drag must not steal the CC's Esc/arrows.
                focusPolicy: Qt.NoFocus
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                from: 0.7; to: 1.8; stepSize: 0.05
                value: sizeRow.preferred
                Accessible.name: sizeRow.label
                onMoved: {
                    if (pressed) WidgetConfig.previewScale(sizeRow.which, Math.round(value * 100) / 100)
                    else sizeRow.commit(value)
                }
                onPressedChanged: if (!pressed) sizeRow.commit(value)
            }
            CCTile {
                id: larger
                Layout.preferredWidth: 42
                Layout.preferredHeight: 40
                text: "+"
                Accessible.name: sizeRow.label + I18n.t(": увеличить", ": increase")
                enabled: sizeRow.preferred < 1.7999
                keyboardFocused: pageWidgets.isFocused(sizeRow.actions, 1)
                onClicked: sizeRow.commit(sizeRow.preferred + 0.05)
            }
            CCTile {
                id: resetSize
                Layout.preferredWidth: Math.round(64 * FontConfig.scale)
                Layout.preferredHeight: 40
                text: "100%"
                Accessible.name: sizeRow.label + I18n.t(": сбросить до 100%", ": reset to 100%")
                enabled: Math.abs(sizeRow.preferred - 1) > 0.001
                keyboardFocused: pageWidgets.isFocused(sizeRow.actions, 2)
                onClicked: sizeRow.commit(1)
            }
        }
    }

    Column {
        id: widgetsCol
        width: parent.width
        spacing: 12
        bottomPadding: 16

        Text {
            text: I18n.t("Часы на рабочем столе", "Desktop clock")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((14) * FontConfig.scale)
            font.bold: true
        }

        RowLayout {
            width: parent.width
            CCTile {
                id: editTile
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(42, Math.round(42 * FontConfig.scale))
                text: WidgetConfig.editMode ? I18n.t("Завершить редактирование", "Finish editing") : I18n.t("Редактировать виджеты", "Edit widgets")
                active: WidgetConfig.editMode
                keyboardFocused: pageWidgets.isFocused(pageWidgets.editActions, 0)
                onClicked: WidgetConfig.setEditMode(!WidgetConfig.editMode)
            }
            CCTile {
                id: resetTile
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(42, Math.round(42 * FontConfig.scale))
                text: I18n.t("Сбросить положение", "Reset positions")
                keyboardFocused: pageWidgets.isFocused(pageWidgets.editActions, 1)
                onClicked: WidgetConfig.resetPositions()
            }
        }

        SizeRow { id: clockSize; which: "clock"; label: I18n.t("Размер часов", "Clock size") }
        SizeRow { id: statsSize; which: "stats"; label: I18n.t("Размер статистики", "Statistics size") }
        Text {
            width: parent.width
            wrapMode: Text.Wrap
            color: WidgetConfig.saveFailed ? Theme.red : Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round(11 * FontConfig.scale)
            text: WidgetConfig.saveFailed ? I18n.t("Не удалось записать настройки виджетов.", "Could not save widget settings.")
                : I18n.t("На небольшом экране виджет уменьшается до свободного места. Выбранный размер сохраняется.",
                         "On a small display, widgets shrink to fit the free space. Your preferred size is kept.")
        }

        Item {
            width: parent.width
            height: clockStyleGrid.implicitHeight

            CCTileGrid {
                id: clockStyleGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 110
                tileHeight: 76
                model: WidgetConfig.clockStyles
                tileDelegate: CCTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: clockStyleGrid.tileWidth
                    Layout.preferredHeight: clockStyleGrid.tileHeight
                    width: clockStyleGrid.tileWidth
                    height: clockStyleGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(clockStyleGrid, index)
                    active: WidgetConfig.clockStyle === modelData
                    icon: modelData === "analog" ? "󱑂" : (modelData === "minimal" ? "󰦪" : "󰺗")
                    text: modelData === "analog" ? I18n.t("Круглые", "Round") : (modelData === "minimal" ? I18n.t("Минимальные", "Minimal") : I18n.t("Обычные", "Standard"))
                    onClicked: WidgetConfig.setClockStyle(modelData)
                }
            }
        }

        Text {
            text: I18n.t("Статистика", "Statistics")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((14) * FontConfig.scale)
            font.bold: true
        }

        Text {
            width: parent.width
            text: I18n.t("Кольца или живой график за последние 60 секунд.", "Rings or a live graph of the last 60 seconds.")
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)
            wrapMode: Text.WordWrap
        }

        Item {
            width: parent.width
            height: statsModeGrid.implicitHeight

            CCTileGrid {
                id: statsModeGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 110
                tileHeight: 76
                model: WidgetConfig.statsModes
                tileDelegate: CCTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: statsModeGrid.tileWidth
                    Layout.preferredHeight: statsModeGrid.tileHeight
                    width: statsModeGrid.tileWidth
                    height: statsModeGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(statsModeGrid, index)
                    active: WidgetConfig.statsMode === modelData
                    icon: modelData === "graph" ? "󰄪" : (modelData === "minimal" ? "󰦪" : "󰞯")
                    text: modelData === "graph" ? I18n.t("График", "Graph") : (modelData === "minimal" ? I18n.t("Минимальные", "Minimal") : I18n.t("Кольца", "Rings"))
                    onClicked: WidgetConfig.setStatsMode(modelData)
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.chipFill }

        Text {
            text: I18n.t("Угол часов", "Clock corner")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)
            font.bold: true
        }

        Item {
            width: parent.width
            height: clockPosGrid.implicitHeight

            CCTileGrid {
                id: clockPosGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: Math.ceil(96 * Math.max(1, FontConfig.scale))
                tileHeight: 82
                model: WidgetConfig.positions
                tileDelegate: CCCornerTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: clockPosGrid.tileWidth
                    Layout.preferredHeight: Math.max(clockPosGrid.tileHeight, implicitHeight)
                    corner: modelData
                    keyboardFocused: pageWidgets.isFocused(clockPosGrid, index)
                    active: WidgetConfig.clockPosition === modelData
                    onClicked: WidgetConfig.setClockPosition(modelData)
                }
            }
        }

        Text {
            width: parent.width
            text: I18n.t("Своё положение", "Custom position")
            visible: WidgetConfig.clockPosition === "custom"
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)}

        Text {
            text: I18n.t("Угол статистики", "Stats corner")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)
            font.bold: true
        }

        Item {
            width: parent.width
            height: statsPosGrid.implicitHeight

            CCTileGrid {
                id: statsPosGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: Math.ceil(96 * Math.max(1, FontConfig.scale))
                tileHeight: 82
                model: WidgetConfig.positions
                tileDelegate: CCCornerTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: statsPosGrid.tileWidth
                    Layout.preferredHeight: Math.max(statsPosGrid.tileHeight, implicitHeight)
                    corner: modelData
                    keyboardFocused: pageWidgets.isFocused(statsPosGrid, index)
                    active: WidgetConfig.statsPosition === modelData
                    onClicked: WidgetConfig.setStatsPosition(modelData)
                }
            }
        }

        Text {
            width: parent.width
            text: I18n.t("Своё положение", "Custom position")
            visible: WidgetConfig.statsPosition === "custom"
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)}

        Text {
            text: I18n.t("Расположение метрик", "Metrics layout")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)
            font.bold: true
        }

        Item {
            width: parent.width
            height: orientationGrid.implicitHeight

            CCTileGrid {
                id: orientationGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 110
                tileHeight: 68
                model: WidgetConfig.orientations
                tileDelegate: CCTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: orientationGrid.tileWidth
                    Layout.preferredHeight: orientationGrid.tileHeight
                    width: orientationGrid.tileWidth
                    height: orientationGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(orientationGrid, index)
                    active: WidgetConfig.statsOrientation === modelData
                    icon: modelData === "row" ? "󰡎" : "󰡏"
                    text: modelData === "row" ? I18n.t("Строка", "Row") : I18n.t("Колонка", "Column")
                    onClicked: WidgetConfig.setStatsOrientation(modelData)
                }
            }
        }

        Text {
            text: I18n.t("Видимость и секунды", "Visibility and seconds")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)
            font.bold: true
        }

        Item {
            width: parent.width
            height: visibilityGrid.implicitHeight

            CCTileGrid {
                id: visibilityGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 96
                tileHeight: 76
                model: ["seconds", "clocks", "stats"]
                tileDelegate: CCTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: visibilityGrid.tileWidth
                    Layout.preferredHeight: visibilityGrid.tileHeight
                    width: visibilityGrid.tileWidth
                    height: visibilityGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(visibilityGrid, index)
                    active: modelData === "seconds" ? WidgetConfig.clockShowSeconds
                          : modelData === "clocks" ? WidgetConfig.clocksEnabled
                          : WidgetConfig.statsEnabled
                    icon: modelData === "seconds" ? "󰔛" : (modelData === "clocks" ? "󰥔" : "󰄨")
                    text: modelData === "seconds" ? I18n.t("Секунды", "Seconds") : (modelData === "clocks" ? I18n.t("Часы", "Clock") : I18n.t("Статистика", "Statistics"))
                    onClicked: {
                        if (modelData === "seconds") WidgetConfig.setClockShowSeconds(!WidgetConfig.clockShowSeconds)
                        else if (modelData === "clocks") WidgetConfig.setClocksEnabled(!WidgetConfig.clocksEnabled)
                        else WidgetConfig.setStatsEnabled(!WidgetConfig.statsEnabled)
                    }
                }
            }
        }

        Text {
            visible: ExtensionService.widgets.length > 0
            width: parent.width
            text: I18n.t("Виджеты расширений", "Extension widgets")
            textFormat: Text.PlainText
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round(14 * FontConfig.scale)
            font.bold: true
        }
        ExtensionWidgetShelf {
            objectName: "extension-widget-catalog"
            width: parent.width
            visible: count > 0
            widgets: ExtensionService.widgets
        }
    }
}
