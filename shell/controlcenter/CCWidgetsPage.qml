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
        groups: [visibilityGrid, clockStyleGrid, clockSize.actions, clockPosGrid,
                 statsModeGrid, statsSize.actions, orientationGrid, statsPosGrid, editGrid, gridSwitches, spacingGrid]
    }

    anchors.fill: parent
    clip: true
    contentWidth: width
    contentHeight: widgetsCol.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    function isFocused(grid, idx) {
        return pageWidgets.gridNavigation.isFocused(grid, idx)
    }


    function togglePlacement() {
        const entering = !WidgetConfig.editMode
        WidgetConfig.setEditMode(entering)
        // The Control Center covers the draggable panels; remove it from the
        // input path. On return, "Done" only leaves edit mode.
        if (entering && pageWidgets.cc) pageWidgets.cc.visible = false
    }

    component SectionTitle: Text {
        width: parent.width
        wrapMode: Text.Wrap
        color: Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(14 * FontConfig.scale)
        font.bold: true
        Accessible.role: Accessible.Heading
    }

    component Hint: Text {
        width: parent.width
        wrapMode: Text.Wrap
        color: Theme.fgMuted
        font.family: FontConfig.family
        font.pixelSize: Math.round(11 * FontConfig.scale)
    }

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
                objectName: "widget-" + sizeRow.which + "-size-decrease"
                Layout.preferredWidth: 42
                Layout.preferredHeight: 40
                text: "−"
                Accessible.name: sizeRow.label + I18n.t(": уменьшить", ": decrease")
                enabled: sizeRow.preferred > 0.7001
                keyboardFocused: pageWidgets.isFocused(sizeRow.actions, 0)
                onClicked: sizeRow.commit(sizeRow.preferred - 0.05)
            }
            Slider {
                id: widgetScale
                // The companion −/+ tiles already provide the same keyboard
                // adjustment. A pointer drag must not steal the CC's Esc/arrows.
                focusPolicy: Qt.NoFocus
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                from: 0.7; to: 1.8; stepSize: 0.05
                value: sizeRow.preferred
                Accessible.name: sizeRow.label
                implicitHeight: Math.max(40, Math.round(30 * FontConfig.scale))
                padding: 6
                background: Rectangle {
                    x: widgetScale.leftPadding
                    y: widgetScale.topPadding + (widgetScale.availableHeight - height) / 2
                    width: widgetScale.availableWidth
                    height: Math.round(5 * FontConfig.scale)
                    radius: height / 2
                    color: Theme.chipFillHover
                    Rectangle {
                        width: parent.width * widgetScale.visualPosition
                        height: parent.height
                        radius: parent.radius
                        color: Theme.accent
                    }
                }
                handle: Rectangle {
                    implicitWidth: Math.round(18 * FontConfig.scale)
                    implicitHeight: implicitWidth
                    x: widgetScale.leftPadding + widgetScale.visualPosition * (widgetScale.availableWidth - width)
                    y: widgetScale.topPadding + (widgetScale.availableHeight - height) / 2
                    radius: width / 2
                    color: Theme.fg
                    border.color: Theme.accent
                    border.width: 2
                }
                onMoved: {
                    if (pressed) WidgetConfig.previewScale(sizeRow.which, Math.round(value * 100) / 100)
                    else sizeRow.commit(value)
                }
                onPressedChanged: if (!pressed) sizeRow.commit(value)
            }
            CCTile {
                id: larger
                objectName: "widget-" + sizeRow.which + "-size-increase"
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
                objectName: "widget-" + sizeRow.which + "-size-reset"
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
            width: parent.width
            wrapMode: Text.Wrap
            color: WidgetConfig.saveFailed ? Theme.red : Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round(11 * FontConfig.scale)
            visible: WidgetConfig.saveFailed
            text: WidgetConfig.saveFailed ? I18n.t("Не удалось записать настройки виджетов.", "Could not save widget settings.")
                : I18n.t("На небольшом экране виджет уменьшается до свободного места. Выбранный размер сохраняется.",
                         "On a small display, widgets shrink to fit the free space. Your preferred size is kept.")
        }

        Text {
            text: I18n.t("На рабочем столе", "On the desktop")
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
                objectName: "widget-visibility"
                anchors.top: parent.top
                width: parent.width
                minTileWidth: Math.round(100 * FontConfig.scale)
                tileHeight: Math.max(56, Math.round(48 * FontConfig.scale))
                model: ["clocks", "stats", "seconds"]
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

        Rectangle { width: parent.width; height: 1; color: Theme.chipFill }
        SectionTitle { text: I18n.t("Часы на рабочем столе", "Desktop clock") }
        Item {
            width: parent.width
            height: clockStyleGrid.implicitHeight

            CCTileGrid {
                id: clockStyleGrid
                objectName: "widget-clock-styles"
                anchors.top: parent.top
                width: parent.width
                minTileWidth: Math.round(108 * FontConfig.scale)
                tileHeight: Math.max(56, Math.round(48 * FontConfig.scale))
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

        SizeRow { id: clockSize; which: "clock"; label: I18n.t("Размер", "Size") }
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
                tileHeight: Math.max(68, Math.round(54 * FontConfig.scale))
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

        Rectangle { width: parent.width; height: 1; color: Theme.chipFill }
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
                minTileWidth: Math.round(108 * FontConfig.scale)
                tileHeight: Math.max(56, Math.round(48 * FontConfig.scale))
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

        SizeRow { id: statsSize; which: "stats"; label: I18n.t("Размер", "Size") }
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
                minTileWidth: Math.round(108 * FontConfig.scale)
                tileHeight: Math.max(50, Math.round(45 * FontConfig.scale))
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
                tileHeight: Math.max(68, Math.round(54 * FontConfig.scale))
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

        Rectangle { width: parent.width; height: 1; color: Theme.chipFill }
        SectionTitle { text: I18n.t("Расстановка виджетов", "Arrange widgets") }
        Hint {
            text: WidgetConfig.editMode
                ? I18n.t("Перемещение включено. Нажмите «Готово», чтобы закрепить виджеты.",
                         "Placement is active. Select Done to lock the widgets.")
                : I18n.t("Откройте редактирование на рабочем столе. Вернитесь сюда и нажмите «Готово».",
                         "Arrange on the desktop, then return here and select Done.")
        }
        GridLayout {
            id: editGrid
            width: parent.width
            columns: width < Math.round(245 * FontConfig.scale) ? 1 : 2
            columnSpacing: 8
            rowSpacing: 6
            readonly property int count: 2
            function itemAt(index) { return index === 0 ? editTile : resetTile }
            CCTile {
                id: editTile
                objectName: "widget-placement"
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: Math.max(44, Math.round(39 * FontConfig.scale))
                text: WidgetConfig.editMode ? I18n.t("Готово", "Done") : I18n.t("Расставить", "Arrange")
                active: WidgetConfig.editMode
                Accessible.name: WidgetConfig.editMode ? I18n.t("Завершить расстановку виджетов", "Finish arranging widgets")
                    : I18n.t("Закрыть центр и расставить виджеты", "Close the center and arrange widgets")
                keyboardFocused: pageWidgets.isFocused(editGrid, 0)
                onClicked: pageWidgets.togglePlacement()
            }
            CCTile {
                id: resetTile
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: Math.max(44, Math.round(39 * FontConfig.scale))
                text: I18n.t("Сбросить положение", "Reset positions")
                keyboardFocused: pageWidgets.isFocused(editGrid, 1)
                onClicked: WidgetConfig.resetPositions()
            }
        }

        SectionTitle { text: I18n.t("Сетка выравнивания", "Alignment grid") }
        Hint {
            text: I18n.t("Сетка работает при расстановке; изменение шага не сдвигает виджеты.",
                         "Grid works in edit mode; changing spacing leaves widgets in place.")
        }
        CCTileGrid {
            id: gridSwitches
            width: parent.width
            height: implicitHeight
            spacing: 8
            maxColumns: 2
            minTileWidth: Math.round(158 * Math.max(1, FontConfig.scale))
            model: ["visible", "snap"]
            tileDelegate: CCSwitch {
                id: gridSwitch
                required property string modelData
                required property int index
                objectName: "widget-grid-" + modelData
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: Math.floor(gridSwitches.tileWidth)
                Layout.preferredHeight: implicitHeight
                text: modelData === "visible" ? I18n.t("Показать сетку", "Show grid") : I18n.t("Привязка к сетке", "Snap to grid")
                checked: modelData === "visible" ? WidgetConfig.gridVisible : WidgetConfig.gridSnap
                Accessible.name: text
                Accessible.checkable: true
                Accessible.checked: checked
                keyboardFocused: pageWidgets.isFocused(gridSwitches, index)
                onToggled: {
                    if (modelData === "visible") WidgetConfig.setGridVisible(checked)
                    else WidgetConfig.setGridSnap(checked)
                }
                function activate() { gridSwitch.click() }
            }
        }
        Column {
            width: parent.width
            spacing: 5
            Hint { text: I18n.t("Шаг сетки (пиксели)", "Grid spacing (pixels)") }
            CCTileGrid {
                id: spacingGrid
                width: parent.width
                height: implicitHeight
                maxColumns: 5
                spacing: 6
                minTileWidth: Math.round(47 * Math.max(1, FontConfig.scale))
                tileHeight: Math.max(42, Math.round(34 * FontConfig.scale))
                model: WidgetConfig.gridSizes
                tileDelegate: CCTile {
                    required property int modelData
                    required property int index
                    objectName: "widget-grid-step-" + modelData
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: Math.floor(spacingGrid.tileWidth)
                    Layout.preferredHeight: spacingGrid.tileHeight
                    text: String(modelData)
                    active: WidgetConfig.gridSize === modelData
                    Accessible.role: Accessible.RadioButton
                    Accessible.checkable: true
                    Accessible.checked: active
                    Accessible.name: I18n.t("Шаг сетки: ", "Grid spacing: ") + modelData + I18n.t(" пкс", " px")
                    keyboardFocused: pageWidgets.isFocused(spacingGrid, index)
                    onClicked: WidgetConfig.setGridSize(modelData)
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
