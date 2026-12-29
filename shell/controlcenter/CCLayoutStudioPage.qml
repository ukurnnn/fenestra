pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: studio
    property var cc: null
    LayoutHistory { id: history }
    readonly property bool canReplay: !!cc && cc.visible && cc.activePage === studio
        && !monitor.gesture && !monitor.edgeDrag && !desktop.origin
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
        if (perScreen) {
            const defaults = {clock:"top-right", stats:"top-left", dock:"bottom", bar:"top", island:"top", extensions:"auto"}
            const changes = {position:defaults[part]}
            if (tab === "widgets") changes.scale = 1
            edit(changes)
        } else if (tab === "bar") BarConfig.setPosition("top")
        else if (tab === "dock") DockConfig.setPosition("bottom")
        else {
            WidgetConfig.previewScale(widget, 1)
            if (widget === "clock") WidgetConfig.setClockPosition("top-right")
            else WidgetConfig.setStatsPosition("top-left")
        }
    }
    readonly property bool perScreen: outputs.local
    readonly property var previewScreen: perScreen ? (cc?.layoutScreen ?? cc?.screen ?? MonitorLayouts.primary)
        : BarConfig.placement.screen
    onPerScreenChanged: if (!perScreen && (tab === "island" || tab === "extensions")) tab = "widgets"
    readonly property bool watchingMap: visible && !!cc?.visible && cc.activePage === studio
        && desktop.y + desktop.height > contentY && desktop.y < contentY + height
    readonly property var grid: WidgetConfig.gridOn(previewScreen)
    readonly property bool editing: WidgetConfig.editOn(previewScreen)
    readonly property var others: Quickshell.screens.filter(s => s !== previewScreen)
    readonly property string part: tab === "widgets" ? widget : tab
    readonly property var settings: MonitorLayouts.settings(previewScreen, part)
    readonly property var bar: MonitorLayouts.settings(previewScreen, "bar")
    readonly property var vertical: bar.position === "left" || bar.position === "right"
    function edit(changes) {
        if (previewScreen) MonitorLayouts.patch(previewScreen, part, changes)
    }
    function place(part, from, to, changes) {
        if (!from || !to) return
        if (from === to) MonitorLayouts.patch(to, part, changes)
        else MonitorLayouts.move(part, from, to, changes)
        selectOutput(to.name)
        selectPart(part, false)
    }
    // Selection only; the owners remain the sole source of persisted settings.
    property string tab: "widgets"
    property string widget: "clock"
    property string section: "left"
    property string module: "workspaces"
    readonly property var sectionIds: ["left", "center", "right"]
    readonly property var sectionModules: bar.moduleOrder?.[section] ?? []
    readonly property string currentModule: sectionModules.includes(module) ? module : (sectionModules[0] ?? "")
    readonly property int moduleIndex: sectionModules.indexOf(currentModule)
    readonly property bool barHere: perScreen || BarConfig.placement.onScreen(previewScreen)
    readonly property bool dockHere: perScreen || DockConfig.placement.onScreen(previewScreen)
    readonly property bool clockHere: perScreen || sameOutput(previewScreen, cc?.clockWidgetScreen)
    readonly property bool statsHere: perScreen || sameOutput(previewScreen, cc?.statsWidgetScreen)
    readonly property bool widgetHere: widget === "clock" ? clockHere : statsHere
    readonly property string widgetName: widget === "clock" ? I18n.t("Часы", "Clock") : I18n.t("Мониторинг", "System monitor")
    readonly property var widgetRect: perScreen ? cc?.boundsOn(previewScreen, widget)
        : widget === "clock" ? cc?.clockWidgetRect : cc?.statsWidgetRect
    readonly property var widgetScreen: widget === "clock" ? cc?.clockWidgetScreen : cc?.statsWidgetScreen
    readonly property var widgetSettings: MonitorLayouts.settings(previewScreen, widget)
    readonly property string widgetPosition: widgetSettings.position
    readonly property bool widgetEnabled: widgetSettings.enabled
    readonly property bool canArrange: (clockHere && MonitorLayouts.settings(previewScreen, "clock").enabled)
        || (statsHere && MonitorLayouts.settings(previewScreen, "stats").enabled)
    readonly property var gridNavigation: CCGridNavigation {
        page: studio
        groups: [outputs, visibility, edits, tabs, arrange, widgetSelector, corners, gridOptions, steps,
                 panelEdges, appearance, options, sizes, sections, modules, moduleActions, destinations,
                 moves, copies, profiles, targets, editors]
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
        if (desktop.origin) { desktop.cancelGesture(); return true }
        if (!monitor.gesture && !monitor.edgeDrag) return false
        monitor.cancelGesture()
        return true
    }
    function selectPart(part, scroll = true) {
        if (!part) return
        if (part === "clock" || part === "stats") {
            widget = part
            tab = "widgets"
            return // Keep the map under the pointer throughout a gesture.
        }
        tab = part
        // The panel and dock still open their detailed inspectors.
        if (scroll) Qt.callLater(() => { contentY = Math.max(0, Math.min(tabs.y - 6, contentHeight - height)) })
    }
    function selectOutput(name) {
        const output = Quickshell.screens.find(s => s.name === name)
        if (!output) return
        if (cc) cc.layoutOutputId = MonitorLayouts.idFor(output)
        if (!widgetHere) {
            if (clockHere) widget = "clock"
            else if (statsHere) widget = "stats"
        }
    }

    function partName(kind) {
        switch (kind) {
        case "clock": return I18n.t("Часы", "Clock")
        case "stats": return I18n.t("Мониторинг", "System monitor")
        case "bar": return I18n.t("Панель", "Bar")
        case "dock": return I18n.t("Док", "Dock")
        case "extensions": return I18n.t("Расширения", "Extensions")
        case "island": return "Dynamic Island"
        default: return I18n.t("Виджеты", "Widgets")
        }
    }
    function sectionLabel(s) { return BarConfig.sectionLabel(s, vertical) }
    function moduleHidden(id) { return bar.hiddenModules?.includes(id) ?? false }
    function editModule(action, destination) {
        const id = currentModule
        if (!id) return
        module = id
        if (!perScreen) {
            if (action === "show") BarConfig.setModuleHidden(id, !moduleHidden(id))
            else if (destination) BarConfig.moveModuleToSection(id, destination)
            else BarConfig.moveModule(id, action === "previous" ? -1 : 1)
        } else if (action === "show") {
            const list = bar.hiddenModules ?? []
            edit({hiddenModules: moduleHidden(id) ? list.filter(m => m !== id) : list.concat(id)})
        } else {
            const slot = destination ? bar.moduleOrder[destination].length : moduleIndex + (action === "previous" ? -1 : 2)
            const order = BarConfig.reordered(bar.moduleOrder, id, destination || section, slot)
            if (order) edit({moduleOrder:order})
        }
        if (destination) section = destination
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
            text: studio.perScreen ? I18n.t("Карта рабочего стола", "Desktop map") + " · " + studio.where(studio.previewScreen)
                : monitor.wide ? I18n.t("Карта рабочего стола", "Desktop map")
                : I18n.t("Карта: ", "Map: ") + studio.where(studio.previewScreen)
                    + "  ·  " + monitor.ow + " × " + monitor.oh
                    + (monitor.gridPreview ? " · " + I18n.t("сетка ", "grid ") + studio.grid.size : "")
        }
        CCLayoutDisplayPicker {
            id: outputs
            controller: studio.cc
            navigation: studio.gridNavigation
        }
        CCLayoutDesktop {
            id: desktop
            visible: studio.perScreen
            width: parent.width
            height: Math.max(130, Math.min(290 * FontConfig.scale, studio.height * 0.51))
            output: studio.previewScreen
            controller: studio.cc
            watchingBar: studio.watchingMap
            selection: studio.part
            onPicked: (screen, part) => {
                if (!screen) return
                studio.selectOutput(screen.name)
                studio.selectPart(part)
            }
            onDropped: (part, source, destination, changes) => {
                history.begin()
                studio.place(part, source, destination, changes)
                history.finish()
            }
        }
        CCLayoutMonitor {
            id: monitor
            visible: !studio.perScreen
            width: parent.width
            // Prioritize the draggable map without making the scrollable inspector huge.
            height: Math.max(114, Math.min(224 * FontConfig.scale, studio.height * 0.52))
            output: studio.previewScreen
            controller: studio.cc
            watchingBar: visible && studio.visible && !!studio.cc?.visible && studio.cc.activePage === studio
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
            visible: studio.perScreen || !monitor.wide
            text: !studio.perScreen ? monitor.helpText
                : I18n.t("Перетащите элемент на другой экран или к краю. За угол виджета можно изменить размер. Esc отменяет перенос.",
                         "Drag an item to another display or edge. Drag a widget corner to resize it. Esc cancels.")
        }
        Heading { text: I18n.t("Видимость", "Visibility") }
        Actions {
            id: visibility
            rowHeight: 50
            maxColumns: studio.perScreen ? 3 : 4
            model: studio.perScreen ? ["bar", "dock", "island", "clock", "stats", "extensions"].map(id => {
                const shown = MonitorLayouts.settings(studio.previewScreen, id).enabled
                return {id, label:studio.partName(id), active:shown, detail:studio.onOff(shown)}
            }) : [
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
                if (studio.perScreen) MonitorLayouts.patch(studio.previewScreen, e.id, {enabled:!e.active})
                else if (e.id === "dock") DockConfig.setEnabled(!DockConfig.effectiveEnabled)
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
            model: (studio.perScreen ? ["widgets", "bar", "dock", "island", "extensions"] : ["widgets", "bar", "dock"])
                .map(id => ({id, label:studio.partName(id), active:studio.tab === id}))
            onChosen: e => studio.tab = e.id
        }

        Actions {
            id: arrange
            model: studio.tab === "widgets" ? [{id:"edit", active: studio.editing,
                available: studio.editing || studio.canArrange,
                label: studio.editing ? I18n.t("Завершить расстановку", "Finish editing")
                    : I18n.t("Расставить на рабочем столе", "Arrange on desktop")}] : []
            onChosen: {
                const starting = !studio.editing
                WidgetConfig.setEditMode(starting, studio.previewScreen)
                if (starting) studio.cc.visible = false
            }
        }
        Label {
            visible: studio.tab === "widgets"
            text: studio.editing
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
                if (studio.perScreen) studio.edit({position:e.id})
                else if (studio.widget === "clock") WidgetConfig.setClockPosition(e.id)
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
                {id:"show", label:I18n.t("Показывать сетку", "Show edit grid"), detail:studio.onOff(studio.grid.visible), active:studio.grid.visible},
                {id:"snap", label:I18n.t("Привязка к сетке", "Snap to grid"), detail:studio.onOff(studio.grid.snap), active:studio.grid.snap}
            ] : []
            onChosen: e => {
                if (e.id === "show") WidgetConfig.setGridVisible(!studio.grid.visible, studio.previewScreen)
                else WidgetConfig.setGridSnap(!studio.grid.snap, studio.previewScreen)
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
            model: studio.tab === "widgets" ? WidgetConfig.gridSizes.map(size => ({id:size, label:String(size), active:size === studio.grid.size})) : []
            onChosen: e => WidgetConfig.setGridSize(e.id, studio.previewScreen)
        }

        Heading {
            visible: studio.tab !== "widgets"
            text: studio.perScreen ? studio.partName(studio.part) + " · " + studio.where(studio.previewScreen)
                : (studio.tab === "bar" ? I18n.t("Край панели", "Bar edge") : I18n.t("Край дока", "Dock edge"))
                + " · " + (studio.tab === "bar" ? BarConfig.placement.name : DockConfig.placement.name)
        }
        Actions {
            id: panelEdges
            model: studio.tab === "extensions" ? [{id:"auto", label:I18n.t("Авто", "Auto")}]
                .concat(BarConfig.positions.filter(p => p.id === "left" || p.id === "right"))
                .map(p => ({id:p.id, label:p.label, active:p.id === studio.settings.position}))
                : studio.tab !== "widgets" ? BarConfig.positions.map(p => ({id:p.id, label:p.label,
                active:p.id === studio.settings.position,
                available:studio.tab === "bar" ? studio.barHere : studio.dockHere})) : []
            onChosen: e => {
                if (studio.perScreen) studio.edit({position:e.id})
                else if (studio.tab === "bar") BarConfig.setPosition(e.id)
                else DockConfig.setPosition(e.id)
            }
        }

        Actions {
            id: appearance
            model: {
                if (!studio.perScreen) return []
                const label = {
                    islands:I18n.t("Островки", "Islands"), dynamic:"Dynamic Island",
                    monolithic:I18n.t("Монолитный", "Unified"), full:I18n.t("На всю ширину", "Full width"),
                    digital:I18n.t("Цифровые", "Digital"), analog:I18n.t("Аналоговые", "Analog"),
                    minimal:I18n.t("Минимализм", "Minimal"), graph:I18n.t("Графики", "Graphs"), rings:I18n.t("Кольца", "Rings")
                }
                const choices = studio.part === "bar" ? ["islands","dynamic","monolithic","full"]
                    : studio.part === "clock" ? WidgetConfig.clockStyles
                    : studio.part === "stats" ? WidgetConfig.statsModes : []
                return choices.map(id => ({id, label:label[id], active:id === (studio.settings.mode ?? studio.settings.style)}))
            }
            onChosen: e => studio.edit(studio.part === "stats" ? {mode:e.id} : {style:e.id})
        }
        Actions {
            id: options
            model: {
                if (!studio.perScreen) return []
                const s = studio.settings
                switch (studio.part) {
                case "clock": return [{id:"showSeconds", label:I18n.t("Секунды", "Seconds"), active:s.showSeconds}]
                case "stats": return [{id:"row", label:I18n.t("В ряд", "Row"), active:s.orientation === "row"},
                                     {id:"column", label:I18n.t("Столбцом", "Column"), active:s.orientation === "column"}]
                case "dock": return [{id:"magnification", label:I18n.t("Увеличение", "Magnification"), active:s.magnification}]
                case "bar":
                case "island": {
                    const options = [{id:"compact", label:I18n.t("Компактный", "Compact"), active:s.compact}]
                    if (studio.part === "bar" && !studio.vertical)
                        options.push({id:"showSeconds", label:I18n.t("Секунды", "Seconds"), active:s.showSeconds})
                    return options
                }
                default: return []
                }
            }
            onChosen: e => studio.edit(studio.part === "stats" ? {orientation:e.id} : {[e.id]:!e.active})
        }
        Actions {
            id: sizes
            minTileWidth: Math.round(64 * FontConfig.scale)
            maxColumns: 5
            model: !studio.perScreen ? [] : studio.part === "dock"
                ? [24,32,40,48,56].map(id => ({id, label:id + " px", active:studio.settings.iconSize === id}))
                : studio.tab === "widgets" ? [0.7,0.85,1,1.25,1.5].map(id =>
                    ({id, label:Math.round(id * 100) + "%", active:studio.settings.scale === id})) : []
            onChosen: e => studio.edit(studio.part === "dock" ? {iconSize:e.id} : {scale:e.id})
        }

        Heading { visible: studio.tab === "bar"; text: I18n.t("Секции панели", "Bar sections") }
        Actions {
            id: sections
            maxColumns: 3
            model: studio.tab === "bar" ? studio.sectionIds.map(s => ({id:s, label: studio.sectionLabel(s)
                + " · " + (studio.bar.moduleOrder[s]?.length ?? 0), active:studio.section === s})) : []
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
                detail:studio.moduleHidden(m) ? I18n.t("Скрыт", "Hidden") : "",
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
                {id:"show", label:studio.moduleHidden(studio.currentModule) ? I18n.t("Показать", "Show") : I18n.t("Скрыть", "Hide")}
            ] : []
            onChosen: e => studio.editModule(e.id, null)
        }
        Label {
            visible: studio.tab === "bar" && !!studio.currentModule
            text: I18n.t("Перенести в секцию", "Move to section")
        }
        Actions {
            id: destinations
            maxColumns: 2
            model: studio.tab === "bar" && studio.currentModule ? studio.sectionIds.filter(s => s !== studio.section)
                .map(s => ({id:s, label:studio.sectionLabel(s)})) : []
            onChosen: e => studio.editModule("move", e.id)
        }

        Heading {
            visible: moves.count > 0
            text: I18n.t("Переместить на другой экран", "Move to another display") + " · " + studio.partName(studio.part)
        }
        Actions {
            id: moves
            model: studio.settings.enabled ? studio.others.map(s => ({id:s, label:s.name})) : []
            onChosen: e => studio.place(studio.part, studio.previewScreen, e.id, {})
        }
        Heading {
            visible: copies.count > 0
            text: I18n.t("Скопировать всю раскладку с ", "Copy the entire layout from ") + studio.where(studio.previewScreen)
        }
        Actions {
            id: copies
            model: studio.others.map(s => ({id:s, label:s.name}))
            onChosen: e => MonitorLayouts.copy(studio.previewScreen, e.id)
        }
        Actions {
            id: profiles
            minTileWidth: Math.round(184 * FontConfig.scale)
            model: !studio.perScreen ? [{id:"custom", label:I18n.t("Настроить профиль экрана", "Customize display profile")}]
                : MonitorLayouts.profiles[MonitorLayouts.idFor(studio.previewScreen)] ?
                    [{id:"reset", label:I18n.t("Сбросить профиль экрана", "Reset display profile")}] : []
            onChosen: e => {
                if (e.id === "reset") MonitorLayouts.reset(studio.previewScreen)
                else {
                    // Materialize the selected item's defaults so the detailed
                    // inspectors and desktop gestures share the same scope.
                    studio.edit({})
                    studio.contentY = 0
                }
            }
        }
        Heading {
            visible: targets.count > 0
            text: I18n.t("Экран уведомлений и команд клавиатуры", "Display for notifications and keyboard commands")
        }
        Actions {
            id: targets
            model: !studio.perScreen && !MonitorLayouts.targetId ? [] : [{id:null,
                label:I18n.t("По фокусу", "Follow focus"), active:!MonitorLayouts.targetId}]
                .concat(Quickshell.screens.map(s => ({id:s, label:s.name, active:MonitorLayouts.idFor(s) === MonitorLayouts.targetId})))
            onChosen: e => MonitorLayouts.selectTarget(e.id)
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
