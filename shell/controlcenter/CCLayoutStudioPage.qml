pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: studio
    property var cc: null
    LayoutHistory { id: history }
    readonly property bool canReplay: !!cc && cc.visible && cc.activePage === studio && !monitor.gesture && !monitor.edgeDrag
    Shortcut {
        sequence: "Ctrl+Z"
        enabled: studio.canReplay
        onActivated: history.replay(false)
    }
    Shortcut {
        sequences: ["Ctrl+Shift+Z", "Ctrl+Y"]
        enabled: studio.canReplay
        onActivated: history.replay(true)
    }
    function resetSelected() {
        if (tab === "bar") BarConfig.setPosition("top")
        else if (tab === "dock") DockConfig.setPosition("bottom")
        else {
            WidgetConfig.previewScale(widget, 1)
            if (widget === "clock") WidgetConfig.setClockPosition("top-right")
            else WidgetConfig.setStatsPosition("top-left")
        }
    }
    property string previewOutput: ""
    readonly property var previewScreen: Quickshell.screens.find(s => s.name === previewOutput)
        ?? BarConfig.placement.screen
    // Selection only; the owners remain the sole source of persisted settings.
    property string tab: "widgets"
    property string widget: "clock"
    property string section: "left"
    property string module: "workspaces"
    readonly property var sectionIds: ["left", "center", "right"]
    readonly property var sectionModules: BarConfig.moduleOrder[section] ?? []
    readonly property string currentModule: sectionModules.includes(module) ? module : (sectionModules[0] ?? "")
    readonly property int moduleIndex: sectionModules.indexOf(currentModule)
    readonly property bool barHere: BarConfig.placement.onScreen(previewScreen)
    readonly property bool dockHere: DockConfig.placement.onScreen(previewScreen)
    readonly property bool clockHere: sameOutput(previewScreen, cc?.clockWidgetScreen)
    readonly property bool statsHere: sameOutput(previewScreen, cc?.statsWidgetScreen)
    readonly property bool widgetHere: widget === "clock" ? clockHere : statsHere
    readonly property string widgetName: widget === "clock" ? I18n.t("Часы", "Clock") : I18n.t("Мониторинг", "System monitor")
    readonly property var widgetRect: widget === "clock" ? cc?.clockWidgetRect : cc?.statsWidgetRect
    readonly property var widgetScreen: widget === "clock" ? cc?.clockWidgetScreen : cc?.statsWidgetScreen
    readonly property string widgetPosition: widget === "clock" ? WidgetConfig.clockPosition : WidgetConfig.statsPosition
    readonly property bool widgetEnabled: widget === "clock" ? WidgetConfig.clocksEnabled : WidgetConfig.statsEnabled
    readonly property bool canArrange: (clockHere && WidgetConfig.clocksEnabled) || (statsHere && WidgetConfig.statsEnabled)
    readonly property var gridNavigation: CCGridNavigation {
        page: studio
        groups: [outputs, visibility, edits, tabs, arrange, widgetSelector, corners, gridOptions, steps,
                 panelEdges, sections, modules, moduleActions, destinations, editors]
    }

    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: body.implicitHeight

    // Home returns to the monitor map when it and the first focused button
    // both fit; on a short output leave the whole active button reachable.
    function showMapAtStart() {
        if (!cc || !gridNavigation.focused || cc.contentFocusIndex !== 0) return
        const first = gridNavigation.itemAt(0)
        if (!first) return
        const bottom = contentItem.mapFromItem(first, 0, first.height).y
        contentY = Math.max(0, Math.min(Math.max(0, contentHeight-height), bottom-height+4))
    }
    Connections {
        target: studio.cc
        function onContentFocusIndexChanged() {
            if (studio.cc.contentFocusIndex === 0) Qt.callLater(studio.showMapAtStart)
        }
    }

    function sameOutput(a, b) { return !!a && !!b && a.name === b.name }
    function onOff(v) { return v ? I18n.t("Вкл.", "On") : I18n.t("Выкл.", "Off") }
    function where(s) { return s?.name || "—" }
    function cornerName(id) {
        switch (id) {
        case "top-left": return I18n.t("Сверху слева", "Top left")
        case "top-right": return I18n.t("Сверху справа", "Top right")
        case "bottom-left": return I18n.t("Снизу слева", "Bottom left")
        case "bottom-right": return I18n.t("Снизу справа", "Bottom right")
        default: return I18n.t("Вручную", "Custom")
        }
    }
    function cancelInteraction() {
        if (!monitor.gesture && !monitor.edgeDrag) return false
        monitor.cancelGesture()
        return true
    }
    function selectPart(part) {
        if (part === "clock" || part === "stats") {
            widget = part
            tab = "widgets"
            return // Keep the map under the pointer throughout a gesture.
        }
        tab = part
        // The panel and dock still open their detailed inspectors.
        Qt.callLater(() => { contentY = Math.max(0, Math.min(tabs.y - 6, contentHeight - height)) })
    }
    function selectOutput(name) {
        previewOutput = name
        if (!widgetHere) {
            if (clockHere) widget = "clock"
            else if (statsHere) widget = "stats"
        }
    }

    component Label: Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: studio.cc?.detailInk ?? Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(11 * FontConfig.scale)
    }
    component Heading: Label {
        topPadding: 5
        color: studio.cc?.labelInk ?? Theme.fg
        font.bold: true
        font.pixelSize: Math.round(13 * FontConfig.scale)
    }
    // A small common vocabulary of real buttons keeps pointer, keyboard, and
    // accessibility activation on the same setter. An empty section has no
    // layout height or keyboard stops.
    component Actions: CCTileGrid {
        id: actions
        property int rowHeight: 40
        signal chosen(var entry)
        visible: count > 0
        width: parent.width
        spacing: 6
        minTileWidth: Math.round(95 * FontConfig.scale)
        maxTileWidth: Math.round(205 * FontConfig.scale)
        maxColumns: 4
        tileHeight: Math.round(rowHeight * FontConfig.scale)
        tileDelegate: CCAction {
            kind: actions === visibility || actions === gridOptions ? CCAction.Toggle
                : modelData.active !== undefined ? CCAction.Choice : CCAction.Secondary
            required property var modelData
            required property int index
            Layout.minimumWidth: 0
            Layout.preferredWidth: Math.floor(actions.tileWidth)
            Layout.fillWidth: true
            Layout.preferredHeight: actions.tileHeight
            text: modelData.label
            subtext: modelData.detail ?? ""
            active: modelData.active === true
            enabled: modelData.available !== false
            keyboardFocused: studio.gridNavigation.isFocused(actions, index)
            onClicked: {
                if (actions === edits && modelData.id !== "reset") {
                    history.replay(modelData.id === "redo")
                    return
                }
                history.begin()
                actions.chosen(modelData)
                history.finish()
            }
        }
    }

    Column {
        id: body
        width: studio.width
        spacing: 8
        bottomPadding: 18

        Heading {
            topPadding: 0
            text: monitor.wide ? I18n.t("Карта рабочего стола", "Desktop map")
                : I18n.t("Карта: ", "Map: ") + studio.where(studio.previewScreen)
                    + "  ·  " + monitor.ow + " × " + monitor.oh
                    + (monitor.gridPreview ? " · " + I18n.t("сетка ", "grid ") + WidgetConfig.gridSize : "")
        }
        Actions {
            id: outputs
            model: Quickshell.screens.length > 1 ? Quickshell.screens.map(s => ({
                id: s.name, label: s.name, active: studio.sameOutput(s, studio.previewScreen)
            })) : []
            onChosen: e => studio.selectOutput(e.id)
        }
        CCLayoutMonitor {
            id: monitor
            width: parent.width
            // Prioritize the draggable map without making the scrollable inspector huge.
            height: Math.max(114, Math.min(224 * FontConfig.scale, studio.height * 0.52))
            output: studio.previewScreen
            controller: studio.cc
            watchingBar: studio.visible && !!studio.cc?.visible && studio.cc.activePage === studio
                && y + height > studio.contentY && y < studio.contentY + studio.height
            selection: studio.tab === "widgets" ? studio.widget : studio.tab
            onPicked: part => studio.selectPart(part)
            onDropped: (part, edge) => {
                history.begin()
                if (part === "bar") BarConfig.setPosition(edge)
                else DockConfig.setPosition(edge)
                history.finish()
                studio.tab = part
            }
        }
        Label {
            visible: !monitor.wide
            text: monitor.helpText
        }
        Heading { text: I18n.t("Видимость", "Visibility") }
        Actions {
            id: visibility
            rowHeight: 50
            model: [
                {id: "dock", label: I18n.t("Док", "Dock"), active: DockConfig.effectiveEnabled,
                 available: studio.dockHere, detail: studio.dockHere ? studio.onOff(DockConfig.effectiveEnabled) : DockConfig.placement.name},
                {id: "clock", label: I18n.t("Часы", "Clock"), active: WidgetConfig.clocksEnabled,
                 available: studio.clockHere, detail: studio.clockHere ? studio.onOff(WidgetConfig.clocksEnabled) : studio.where(studio.cc?.clockWidgetScreen)},
                {id: "stats", label: I18n.t("Мониторинг", "System monitor"), active: WidgetConfig.statsEnabled,
                 available: studio.statsHere, detail: studio.statsHere ? studio.onOff(WidgetConfig.statsEnabled) : studio.where(studio.cc?.statsWidgetScreen)},
                {id: "bar", label: I18n.t("Панель", "Bar"), active: BarConfig.effectiveEnabled,
                 available: studio.barHere, detail: studio.barHere ? studio.onOff(BarConfig.effectiveEnabled) : BarConfig.placement.name}
            ]
            onChosen: e => {
                if (e.id === "dock") DockConfig.setEnabled(!DockConfig.effectiveEnabled)
                else if (e.id === "bar") BarConfig.setEnabled(!BarConfig.effectiveEnabled)
                else if (e.id === "clock") WidgetConfig.setClocksEnabled(!WidgetConfig.clocksEnabled)
                else WidgetConfig.setStatsEnabled(!WidgetConfig.statsEnabled)
            }
        }

        Actions {
            id: edits
            maxColumns: 3
            model: [
                {id:"undo", label:I18n.t("Отменить", "Undo"), available:history.past.length > 0},
                {id:"redo", label:I18n.t("Повторить", "Redo"), available:history.future.length > 0},
                {id:"reset", label:I18n.t("Сбросить", "Reset item"),
                    available:studio.tab === "widgets" ? studio.widgetHere : studio.tab === "bar" ? studio.barHere : studio.dockHere}
            ]
            onChosen: studio.resetSelected()
        }
        Heading { text: I18n.t("Расстановка", "Arrange") }
        Actions {
            id: tabs
            maxColumns: 3
            model: [{id:"widgets", label:I18n.t("Виджеты", "Widgets")},
                    {id:"bar", label:I18n.t("Панель", "Bar")},
                    {id:"dock", label:I18n.t("Док", "Dock")}]
                .map(e => ({id:e.id, label:e.label, active:studio.tab === e.id}))
            onChosen: e => studio.tab = e.id
        }

        Actions {
            id: arrange
            model: studio.tab === "widgets" ? [{id:"edit", active: WidgetConfig.editMode,
                available: WidgetConfig.editMode || studio.canArrange,
                label: WidgetConfig.editMode ? I18n.t("Завершить расстановку", "Finish editing")
                    : I18n.t("Расставить на рабочем столе", "Arrange on desktop")}] : []
            onChosen: {
                const starting = !WidgetConfig.editMode
                WidgetConfig.setEditMode(starting)
                if (starting) studio.cc.visible = false
            }
        }
        Label {
            visible: studio.tab === "widgets"
            text: WidgetConfig.editMode
                ? I18n.t("Расстановка включена. Перетащи часы или мониторинг на рабочем столе. Здесь можно её завершить.",
                         "Editing is on. Drag the clock or system monitor on the desktop, then finish here.")
                : I18n.t("Перетащите виджет на карте или откройте расстановку на рабочем столе.",
                         "Drag a widget on the map, or arrange it on the desktop.")
        }
        Heading {
            visible: studio.tab === "widgets"
            text: I18n.t("Положение виджета", "Widget position")
        }
        Actions {
            id: widgetSelector
            maxColumns: 2
            model: studio.tab === "widgets" ? [
                {id:"clock", label:I18n.t("Часы", "Clock"), active:studio.widget === "clock", available:studio.clockHere},
                {id:"stats", label:I18n.t("Мониторинг", "System monitor"), active:studio.widget === "stats", available:studio.statsHere}
            ] : []
            onChosen: e => studio.widget = e.id
        }
        Label {
            visible: studio.tab === "widgets"
            text: !studio.widgetHere ? studio.widgetName + " · " + studio.where(studio.widgetScreen)
                : (!studio.widgetEnabled ? I18n.t("Скрыт", "Hidden") + " · " : "")
                    + studio.cornerName(studio.widgetPosition)
                    + (studio.widgetRect && studio.widgetEnabled ? "  ·  x " + Math.round(studio.widgetRect.x) + "   y " + Math.round(studio.widgetRect.y) : "")
        }
        Actions {
            id: corners
            model: studio.tab === "widgets" && studio.widgetHere ? WidgetConfig.positions.map(p => ({
                id:p, label:studio.cornerName(p), active:p === studio.widgetPosition
            })) : []
            onChosen: e => {
                if (studio.widget === "clock") WidgetConfig.setClockPosition(e.id)
                else WidgetConfig.setStatsPosition(e.id)
            }
        }
        Label {
            visible: studio.tab === "widgets" && studio.widgetHere
            text: I18n.t("Углы учитывают панель и док; вручную можно разместить виджет под ними.",
                         "Corner presets avoid the bar and dock. Drag on the map to use the whole screen, including the space behind them.")
        }
        Heading {
            visible: studio.tab === "widgets"
            text: I18n.t("Сетка расстановки", "Alignment grid")
        }
        Actions {
            id: gridOptions
            rowHeight: 54
            maxColumns: 2
            minTileWidth: Math.round(122 * FontConfig.scale)
            model: studio.tab === "widgets" ? [
                {id:"show", label:I18n.t("Показывать сетку", "Show edit grid"), detail:studio.onOff(WidgetConfig.gridVisible), active:WidgetConfig.gridVisible},
                {id:"snap", label:I18n.t("Привязка к сетке", "Snap to grid"), detail:studio.onOff(WidgetConfig.gridSnap), active:WidgetConfig.gridSnap}
            ] : []
            onChosen: e => {
                if (e.id === "show") WidgetConfig.setGridVisible(!WidgetConfig.gridVisible)
                else WidgetConfig.setGridSnap(!WidgetConfig.gridSnap)
            }
        }
        Label {
            visible: studio.tab === "widgets"
            text: I18n.t("Шаг, логические пиксели", "Spacing in logical pixels")
        }
        Actions {
            id: steps
            rowHeight: 36
            minTileWidth: Math.round(46 * FontConfig.scale)
            maxColumns: 5
            model: studio.tab === "widgets" ? WidgetConfig.gridSizes.map(size => ({id:size, label:String(size), active:size === WidgetConfig.gridSize})) : []
            onChosen: e => WidgetConfig.setGridSize(e.id)
        }

        Heading {
            visible: studio.tab !== "widgets"
            text: (studio.tab === "bar" ? I18n.t("Край панели", "Bar edge") : I18n.t("Край дока", "Dock edge"))
                + " · " + (studio.tab === "bar" ? BarConfig.placement.name : DockConfig.placement.name)
        }
        Actions {
            id: panelEdges
            model: studio.tab !== "widgets" ? BarConfig.positions.map(p => ({id:p.id, label:p.label,
                active:p.id === (studio.tab === "bar" ? BarConfig.effectivePosition : DockConfig.effectivePosition),
                available:studio.tab === "bar" ? studio.barHere : studio.dockHere})) : []
            onChosen: e => {
                if (studio.tab === "bar") BarConfig.setPosition(e.id)
                else DockConfig.setPosition(e.id)
            }
        }

        Heading { visible: studio.tab === "bar"; text: I18n.t("Секции панели", "Bar sections") }
        Actions {
            id: sections
            maxColumns: 3
            model: studio.tab === "bar" ? studio.sectionIds.map(s => ({id:s, label: BarConfig.sectionLabel(s)
                + " · " + (BarConfig.moduleOrder[s]?.length ?? 0), active:studio.section === s})) : []
            onChosen: e => studio.section = e.id
        }
        Label {
            visible: studio.tab === "bar"
            text: studio.sectionModules.length ? I18n.t("Выбери модуль для перемещения или скрытия.", "Select a module to move or hide it.")
                : I18n.t("Пустая секция. Чтобы добавить модуль, выбери его в другой секции.", "Empty section. Select a module in another section to move it here.")
        }
        Actions {
            id: modules
            rowHeight: 51
            maxColumns: 3
            model: studio.tab === "bar" ? studio.sectionModules.map((m,i) => ({id:m,
                label:(i+1) + " · " + (BarConfig.moduleMeta[m]?.name ?? m),
                detail:BarConfig.isModuleHidden(m) ? I18n.t("Скрыт", "Hidden") : "",
                active:m === studio.currentModule})) : []
            onChosen: e => studio.module = e.id
        }
        Heading {
            visible: studio.tab === "bar" && !!studio.currentModule
            text: BarConfig.moduleMeta[studio.currentModule]?.name ?? ""
        }
        Actions {
            id: moduleActions
            maxColumns: 3
            model: studio.tab === "bar" && studio.currentModule ? [
                {id:"previous", label:I18n.t("Раньше", "Earlier"), available:studio.moduleIndex > 0},
                {id:"next", label:I18n.t("Позже", "Later"), available:studio.moduleIndex < studio.sectionModules.length - 1},
                {id:"show", label:BarConfig.isModuleHidden(studio.currentModule) ? I18n.t("Показать", "Show") : I18n.t("Скрыть", "Hide")}
            ] : []
            onChosen: e => {
                const m = studio.currentModule
                studio.module = m
                if (e.id === "show") BarConfig.setModuleHidden(m, !BarConfig.isModuleHidden(m))
                else BarConfig.moveModule(m, e.id === "previous" ? -1 : 1)
            }
        }
        Label {
            visible: studio.tab === "bar" && !!studio.currentModule
            text: I18n.t("Перенести в секцию", "Move to section")
        }
        Actions {
            id: destinations
            maxColumns: 2
            model: studio.tab === "bar" && studio.currentModule ? studio.sectionIds.filter(s => s !== studio.section)
                .map(s => ({id:s, label:BarConfig.sectionLabel(s)})) : []
            onChosen: e => {
                const m = studio.currentModule
                BarConfig.moveModuleToSection(m, e.id)
                studio.section = e.id
                studio.module = m
            }
        }

        Heading { text: I18n.t("Перейти к отдельным настройкам", "Open detailed settings") }
        Actions {
            id: editors
            maxColumns: 3
            model: [
                { id:"bar", label:I18n.t("Настройки панели", "Bar settings") },
                { id:"dock", label:I18n.t("Настройки дока", "Dock settings") },
                { id:"widgets", label:I18n.t("Настройки виджетов", "Widget settings") }
            ]
            onChosen: e => studio.cc.selectPage(e.id)
        }
    }
}
