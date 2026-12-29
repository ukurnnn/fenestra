pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."

Flickable {
    id: pageWidgets
    property var cc: null
    readonly property var grid: WidgetConfig.gridOn(displayPicker.output)
    readonly property bool editing: WidgetConfig.editOn(displayPicker.output)
    readonly property var clock: MonitorLayouts.settings(displayPicker.output, "clock")
    readonly property var stats: MonitorLayouts.settings(displayPicker.output, "stats")
    function toggle(which) {
        const seconds = which === "seconds"
        const part = which === "stats" ? "stats" : "clock"
        const current = seconds ? clock.showSeconds : part === "clock" ? clock.enabled : stats.enabled
        if (displayPicker.local)
            MonitorLayouts.patch(displayPicker.output, part, seconds ? {showSeconds:!current} : {enabled:!current})
        else if (seconds) WidgetConfig.setClockShowSeconds(!current)
        else if (part === "clock") WidgetConfig.setClocksEnabled(!current)
        else WidgetConfig.setStatsEnabled(!current)
    }
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageWidgets
        groups: (displayPicker.local ? [displayPicker] : []).concat([visibilityGrid, clockStyleGrid, clockSize.actions,
                 statsModeGrid, statsSize.actions, orientationGrid, editGrid, gridSwitches, spacingGrid])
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
        const entering = !pageWidgets.editing
        WidgetConfig.setEditMode(entering, displayPicker.output)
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
        readonly property real preferred: which === "clock" ? pageWidgets.clock.scale : pageWidgets.stats.scale
        readonly property var actions: [smaller, larger, resetSize]
        width: parent.width
        spacing: 4
        function commit(n) {
            const value = Math.round(n * 100) / 100
            if (displayPicker.local) MonitorLayouts.patch(displayPicker.output, which, {scale:value})
            else if (which === "clock") WidgetConfig.setClockScale(value)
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
            CCSlider {
                id: widgetScale
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                from: 0.7; to: 1.8; stepSize: 0.05
                value: sizeRow.preferred
                Accessible.name: sizeRow.label
                onStepped: nextValue => sizeRow.commit(nextValue)
                onMoved: {
                    if (!pressed) sizeRow.commit(value)
                    else if (!displayPicker.local && editOutput === displayPicker.output)
                        WidgetConfig.previewScale(sizeRow.which, Math.round(value * 100) / 100)
                }
                // A scale gesture belongs to the display on which it began.
                property var editOutput: null
                onPressedChanged: {
                    if (pressed) editOutput = displayPicker.output
                    else if (editOutput && editOutput === displayPicker.output) sizeRow.commit(value)
                }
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
            CCAction {
                id: resetSize
                kind: CCAction.Link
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

        CCLayoutDisplayPicker {
            id: displayPicker
            controller: pageWidgets.cc
            navigation: pageWidgets.gridNavigation
        }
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
                minTileWidth: Math.round(110 * FontConfig.scale)
                maxTileWidth: Math.round(160 * FontConfig.scale)
                tileHeight: Math.max(42, Math.round(40 * FontConfig.scale))
                model: ["clocks", "stats", "seconds"]
                tileDelegate: CCAction {
                    kind: CCAction.Toggle
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: visibilityGrid.tileWidth
                    Layout.preferredHeight: visibilityGrid.tileHeight
                    width: visibilityGrid.tileWidth
                    height: visibilityGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(visibilityGrid, index)
                    inlineContent: true
                    iconPixelSize: 16
                    active: modelData === "seconds" ? pageWidgets.clock.showSeconds
                          : modelData === "clocks" ? pageWidgets.clock.enabled
                          : pageWidgets.stats.enabled
                    icon: modelData === "seconds" ? "󰔛" : (modelData === "clocks" ? "󰥔" : "󰄨")
                    text: modelData === "seconds" ? I18n.t("Секунды", "Seconds") : (modelData === "clocks" ? I18n.t("Часы", "Clock") : I18n.t("Статистика", "Statistics"))
                    onClicked: pageWidgets.toggle(modelData)
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.chipFill }
        SectionTitle { text: I18n.t("Часы на рабочем столе", "Desktop clock") }
        Item {
            width: parent.width
            height: clockStyleGrid.implicitHeight

            CCChoiceGrid {
                id: clockStyleGrid
                objectName: "widget-clock-styles"
                anchors.top: parent.top
                width: parent.width
                minTileWidth: Math.round(116 * FontConfig.scale)
                maxTileWidth: Math.round(180 * FontConfig.scale)
                tileHeight: Math.max(42, Math.round(40 * FontConfig.scale))
                model: WidgetConfig.clockStyles
                tileDelegate: CCAction {
                    kind: CCAction.Choice
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: clockStyleGrid.tileWidth
                    Layout.preferredHeight: clockStyleGrid.tileHeight
                    width: clockStyleGrid.tileWidth
                    height: clockStyleGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(clockStyleGrid, index)
                    inlineContent: true
                    iconPixelSize: 16
                    active: pageWidgets.clock.style === modelData
                    icon: modelData === "analog" ? "󱑂" : (modelData === "minimal" ? "󰦪" : "󰺗")
                    text: modelData === "analog" ? I18n.t("Круглые", "Round") : (modelData === "minimal" ? I18n.t("Минимальные", "Minimal") : I18n.t("Обычные", "Standard"))
                    onClicked: {
                        if (displayPicker.local) MonitorLayouts.patch(displayPicker.output, "clock", {style:modelData})
                        else WidgetConfig.setClockStyle(modelData)
                    }
                }
            }
        }

        SizeRow { id: clockSize; which: "clock"; label: I18n.t("Размер", "Size") }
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

            CCChoiceGrid {
                id: statsModeGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: Math.round(116 * FontConfig.scale)
                maxTileWidth: Math.round(180 * FontConfig.scale)
                tileHeight: Math.max(42, Math.round(40 * FontConfig.scale))
                model: WidgetConfig.statsModes
                tileDelegate: CCAction {
                    kind: CCAction.Choice
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: statsModeGrid.tileWidth
                    Layout.preferredHeight: statsModeGrid.tileHeight
                    width: statsModeGrid.tileWidth
                    height: statsModeGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(statsModeGrid, index)
                    inlineContent: true
                    iconPixelSize: 16
                    active: pageWidgets.stats.mode === modelData
                    icon: modelData === "graph" ? "󰄪" : (modelData === "minimal" ? "󰦪" : "󰞯")
                    text: modelData === "graph" ? I18n.t("График", "Graph") : (modelData === "minimal" ? I18n.t("Минимальные", "Minimal") : I18n.t("Кольца", "Rings"))
                    onClicked: {
                        if (displayPicker.local) MonitorLayouts.patch(displayPicker.output, "stats", {mode:modelData})
                        else WidgetConfig.setStatsMode(modelData)
                    }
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

            CCChoiceGrid {
                id: orientationGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: Math.round(112 * FontConfig.scale)
                maxTileWidth: Math.round(160 * FontConfig.scale)
                tileHeight: Math.max(42, Math.round(39 * FontConfig.scale))
                model: WidgetConfig.orientations
                tileDelegate: CCAction {
                    kind: CCAction.Choice
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: orientationGrid.tileWidth
                    Layout.preferredHeight: orientationGrid.tileHeight
                    width: orientationGrid.tileWidth
                    height: orientationGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(orientationGrid, index)
                    inlineContent: true
                    iconPixelSize: 16
                    active: pageWidgets.stats.orientation === modelData
                    icon: modelData === "row" ? "󰡎" : "󰡏"
                    text: modelData === "row" ? I18n.t("Строка", "Row") : I18n.t("Колонка", "Column")
                    onClicked: {
                        if (displayPicker.local) MonitorLayouts.patch(displayPicker.output, "stats", {orientation:modelData})
                        else WidgetConfig.setStatsOrientation(modelData)
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.chipFill }
        SectionTitle { text: I18n.t("Расстановка виджетов", "Arrange widgets") }
        Hint {
            text: pageWidgets.editing
                ? I18n.t("Перемещение включено. Нажмите «Готово», чтобы закрепить виджеты.",
                         "Placement is active. Select Done to lock the widgets.")
                : I18n.t("Откройте редактирование на рабочем столе. Вернитесь сюда и нажмите «Готово».",
                         "Arrange on the desktop, then return here and select Done.")
        }
        GridLayout {
            id: editGrid
            width: Math.min(parent.width, columns * Math.round(180 * FontConfig.scale) + (columns - 1) * columnSpacing)
            columns: parent.width < Math.round(245 * FontConfig.scale) ? 1 : 2
            columnSpacing: 8
            rowSpacing: 6
            readonly property int count: 2
            function itemAt(index) { return index === 0 ? editTile : resetTile }
            CCAction {
                id: editTile
                kind: CCAction.Toggle
                objectName: "widget-placement"
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: Math.max(44, Math.round(39 * FontConfig.scale))
                text: pageWidgets.editing ? I18n.t("Готово", "Done") : I18n.t("Расставить", "Arrange")
                active: pageWidgets.editing
                Accessible.name: pageWidgets.editing ? I18n.t("Завершить расстановку виджетов", "Finish arranging widgets")
                    : I18n.t("Закрыть центр и расставить виджеты", "Close the center and arrange widgets")
                keyboardFocused: pageWidgets.isFocused(editGrid, 0)
                onClicked: pageWidgets.togglePlacement()
            }
            CCAction {
                id: resetTile
                kind: CCAction.Link
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: Math.max(44, Math.round(39 * FontConfig.scale))
                text: I18n.t("Сбросить положение", "Reset positions")
                keyboardFocused: pageWidgets.isFocused(editGrid, 1)
                onClicked: {
                    if (displayPicker.local) {
                        MonitorLayouts.patch(displayPicker.output, "clock", {position:"top-right", x:0.8, y:0.06})
                        MonitorLayouts.patch(displayPicker.output, "stats", {position:"top-left", x:0.03, y:0.06})
                    } else WidgetConfig.resetPositions()
                }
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
            maxTileWidth: Math.round(240 * Math.max(1, FontConfig.scale))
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
                checked: modelData === "visible" ? pageWidgets.grid.visible : pageWidgets.grid.snap
                Accessible.name: text
                Accessible.checkable: true
                Accessible.checked: checked
                keyboardFocused: pageWidgets.isFocused(gridSwitches, index)
                onToggled: {
                    if (modelData === "visible") WidgetConfig.setGridVisible(checked, displayPicker.output)
                    else WidgetConfig.setGridSnap(checked, displayPicker.output)
                }
                function activate() { gridSwitch.click() }
            }
        }
        Column {
            width: parent.width
            spacing: 5
            Hint { text: I18n.t("Шаг сетки (пиксели)", "Grid spacing (pixels)") }
            CCChoiceGrid {
                id: spacingGrid
                width: parent.width
                height: implicitHeight
                maxColumns: 5
                spacing: 6
                minTileWidth: Math.round(47 * Math.max(1, FontConfig.scale))
                maxTileWidth: Math.round(74 * Math.max(1, FontConfig.scale))
                tileHeight: Math.max(42, Math.round(34 * FontConfig.scale))
                model: WidgetConfig.gridSizes
                tileDelegate: CCAction {
                    kind: CCAction.Choice
                    required property int modelData
                    required property int index
                    objectName: "widget-grid-step-" + modelData
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: Math.floor(spacingGrid.tileWidth)
                    Layout.preferredHeight: spacingGrid.tileHeight
                    text: String(modelData)
                    active: pageWidgets.grid.size === modelData
                    Accessible.role: Accessible.RadioButton
                    Accessible.checkable: true
                    Accessible.checked: active
                    Accessible.name: I18n.t("Шаг сетки: ", "Grid spacing: ") + modelData + I18n.t(" пкс", " px")
                    keyboardFocused: pageWidgets.isFocused(spacingGrid, index)
                    onClicked: WidgetConfig.setGridSize(modelData, displayPicker.output)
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
