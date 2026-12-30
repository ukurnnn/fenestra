pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import ".."

// All writes go through DockConfig. Desktop entry IDs, never filtered row
// numbers or display names, are the identity across searches and pin changes.
Column {
    id: picker
    required property Flickable page
    readonly property var nav: page.gridNavigation
    property bool orderView: true
    property var output: null
    readonly property var pins: output ? DockConfig.resolvedPinsOn(output) : DockConfig.resolvedPins
    readonly property var sortedApps: DockConfig.availableApps.slice().sort((a,b) =>
        String(a.name).localeCompare(String(b.name)) || String(a.id).localeCompare(String(b.id)))
    property int catalogLimit: 48
    readonly property var catalog: {
        const words = fold(search.text).trim().split(/\s+/).filter(Boolean)
        if (!words.length) return sortedApps
        return sortedApps.filter(app => {
            const haystack = fold(app.name + " " + DockConfig.canonicalPin(app.id))
            return words.every(w => haystack.includes(w))
        })
    }
    readonly property var navigationGroups: [[searchBox], [orderTab, catalogTab], orderView ? orderedActions : catalogGrid,
                                             more.visible ? [more] : []]
    onOrderViewChanged: catalogLimit = 48
    spacing: 7

    function fold(s) { return String(s ?? "").toLowerCase().replace(/ё/g, "е") }
    function startSearch() {
        if (!page.cc) return
        page.cc.navZone = "content"
        focusControl(searchBox)
        search.forceActiveFocus()
    }
    function focusControl(item) {
        if (!item || !page.cc) return
        for (let i=0; i<nav.count; ++i) {
            if (nav.itemAt(i) === item) { page.cc.contentFocusIndex = i; nav.reveal(); return }
        }
    }
    // Return the real keyboard focus to the CC's common arrow/Enter handler.
    function leaveSearch(item) {
        page.cc.selectPage("dock")
        page.cc.navZone = "content"
        focusControl(item || searchBox)
    }
    function selectView(order) {
        if (order) search.clear()
        orderView = order
        if (search.activeFocus) leaveSearch(order ? orderTab : catalogTab)
    }
    function toggleApp(id) {
        const key = DockConfig.canonicalPin(id), wasOrder = orderView
        const idx = pins.findIndex(a => DockConfig.canonicalPin(a.id) === key)
        DockConfig.togglePin(id, output)
        if (!nav.focused || search.activeFocus) return
        Qt.callLater(() => {
            if (wasOrder) {
                const row = pinRows.itemAt(Math.min(idx, pinRows.count - 1))
                focusControl(row ? row.removeButton : catalogTab)
            } else {
                const i = catalog.findIndex(a => DockConfig.canonicalPin(a.id) === key)
                focusControl(i >= 0 ? catalogGrid.itemAt(i) : searchBox)
            }
        })
    }
    function moveApp(id, offset) {
        const key = DockConfig.canonicalPin(id)
        const from = pins.findIndex(app => DockConfig.canonicalPin(app.id) === key)
        const to = from + offset
        if (from < 0 || to < 0 || to >= pins.length) return
        DockConfig.movePinnedApp(from, to, output)
        if (!nav.focused || search.activeFocus) return
        Qt.callLater(() => {
            const row = pinRows.itemAt(pins.findIndex(app => DockConfig.canonicalPin(app.id) === key))
            if (row) focusControl((offset < 0 && row.earlier.enabled) || !row.later.enabled ? row.earlier : row.later)
        })
    }

    Text {
        width: parent.width
        text: I18n.t("Приложения в доке", "Dock applications")
        color: Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(15 * FontConfig.scale)
        font.bold: true
    }
    Rectangle {
        id: searchBox
        width: parent.width
        height: Math.max(42, Math.round(34 * FontConfig.scale))
        radius: Theme.tileRadius
        color: Theme.tileFill(false, false)
        readonly property color ink: Theme.tileInk(false, false, false, color)
        border.width: search.activeFocus || (picker.nav?.focused && picker.page.cc.contentFocusIndex >= 0
            && picker.nav.itemAt(picker.page.cc.contentFocusIndex) === searchBox) ? 2 : 1
        border.color: border.width === 2 ? Theme.controlFocusInk(color, ink) : Theme.chipFillHover
        function activate() { picker.startSearch() }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 3
            spacing: 8
            Text {
                text: "󰍉"
                color: searchBox.ink
                font.family: FontConfig.family
                font.pixelSize: Math.round(16 * FontConfig.scale)
            }
            TextField {
                id: search
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0
                leftPadding: 0; rightPadding: 0; topPadding: 0; bottomPadding: 0
                background: null
                color: searchBox.ink
                placeholderTextColor: Theme.tileInk(false, false, true, searchBox.color)
                placeholderText: I18n.t("Найти по названию или ID", "Find by name or desktop ID")
                Accessible.name: I18n.t("Поиск приложений", "Search applications")
                font.family: FontConfig.family
                font.pixelSize: Math.round(12 * FontConfig.scale)
                selectByMouse: true
                onTextChanged: {
                    picker.catalogLimit = 48
                    if (text.trim()) picker.orderView = false
                }
                onActiveFocusChanged: if (activeFocus) {
                    picker.page.cc.navZone = "content"
                    picker.focusControl(searchBox)
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        if (text) clear()
                        else picker.leaveSearch(searchBox)
                    } else if ([Qt.Key_Down, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) {
                        // Never put focus on Remove just because an empty search was submitted.
                        const first = picker.orderView ? orderTab : catalogGrid.itemAt(0)
                        picker.leaveSearch(first || catalogTab)
                    } else if (event.key === Qt.Key_Tab && !event.modifiers) {
                        picker.leaveSearch(orderTab)
                    } else if (event.key === Qt.Key_Backtab) {
                        picker.leaveSearch(searchBox)
                        picker.nav.move("up")
                    } else return
                    event.accepted = true
                }
            }
            Text {
                visible: !search.activeFocus && !search.text && searchBox.width > 330 * FontConfig.scale
                text: "Ctrl+F"
                rightPadding: 8
                color: Theme.tileInk(false, false, true, searchBox.color)
                font.family: FontConfig.family
                font.pixelSize: Math.round(10 * FontConfig.scale)
            }
            SmallAction {
                id: clearAction
                visible: search.text.length > 0
                label: "×"
                description: I18n.t("Очистить поиск", "Clear search")
                onTriggered: { search.clear(); picker.startSearch() }
            }
        }
    }

    RowLayout {
        width: parent.width
        spacing: 5
        SmallAction {
            id: orderTab
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            label: I18n.t("В доке", "In dock") + " · " + picker.pins.length
            selected: picker.orderView
            onTriggered: picker.selectView(true)
        }
        SmallAction {
            id: catalogTab
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            label: I18n.t("Каталог", "Catalog") + " · " + picker.catalog.length
            selected: !picker.orderView
            onTriggered: picker.selectView(false)
        }
    }

    QtObject {
        id: orderedActions
        readonly property int columns: 3
        readonly property int count: pinRows.count * columns
        function itemAt(i) {
            if (i < 0 || i >= count) return null
            const row = pinRows.itemAt(Math.floor(i/columns))
            return row ? [row.earlier, row.later, row.removeButton][i % columns] : null
        }
    }
    Repeater {
        id: pinRows
        model: picker.orderView ? picker.pins : []
        delegate: Rectangle {
            id: pin
            required property int index
            required property var modelData
            readonly property string title: String(modelData.name || modelData.id)
            property alias earlier: up
            property alias later: down
            property alias removeButton: remove
            width: picker.width
            height: Math.max(48, 37 * FontConfig.scale)
            radius: Theme.tileRadius
            color: Theme.tileFill(false, false)
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 3
                spacing: 4
                Text {
                    Layout.preferredWidth: Math.round(21 * FontConfig.scale)
                    horizontalAlignment: Text.AlignHCenter
                    text: String(pin.index + 1)
                    color: Theme.tileInk(false, false, true, pin.color)
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(10 * FontConfig.scale)
                }
                AppIcon { entry: pin.modelData; ink: Theme.tileInk(false, false, false, pin.color) }
                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: pin.title
                    elide: Text.ElideRight
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(12 * FontConfig.scale)
                    color: Theme.tileInk(false, false, false, pin.color)
                }
                SmallAction {
                    id: up
                    label: "↑"
                    description: I18n.t("Переместить выше", "Move earlier") + ": " + pin.title
                    enabled: pin.index > 0
                    onTriggered: picker.moveApp(pin.modelData.id, -1)
                }
                SmallAction {
                    id: down
                    label: "↓"
                    description: I18n.t("Переместить ниже", "Move later") + ": " + pin.title
                    enabled: pin.index + 1 < picker.pins.length
                    onTriggered: picker.moveApp(pin.modelData.id, 1)
                }
                SmallAction {
                    id: remove
                    label: "−"
                    description: I18n.t("Убрать из дока", "Remove from dock") + ": " + pin.title
                    onTriggered: picker.toggleApp(pin.modelData.id)
                }
            }
        }
    }

    CCTileGrid {
        id: catalogGrid
        visible: !picker.orderView && count > 0
        width: parent.width
        model: picker.orderView ? [] : picker.catalog.slice(0, picker.catalogLimit)
        minTileWidth: Math.round(188 * FontConfig.scale)
        maxColumns: 3
        shrinkToCount: false
        tileHeight: Math.max(47, Math.round(37 * FontConfig.scale))
        spacing: 6
        tileDelegate: Rectangle {
            id: tile
            required property int index
            required property var modelData
            readonly property string title: String(modelData.name || modelData.id)
            readonly property bool pinned: DockConfig.isPinned(modelData.id, picker.output)
            readonly property bool highlighted: picker.nav?.isFocused(catalogGrid, index) ?? false
            readonly property color ink: Theme.tileInk(false, hit.containsMouse, false, color)
            function activate() { picker.toggleApp(modelData.id) }
            Accessible.role: Accessible.CheckBox
            Accessible.name: title
            Accessible.checkable: true
            Accessible.checked: pinned
            Accessible.onToggleAction: activate()
            Layout.preferredWidth: catalogGrid.tileWidth
            Layout.preferredHeight: catalogGrid.tileHeight
            radius: Theme.tileRadius
            color: Theme.tileFill(false, hit.containsMouse)
            border.width: highlighted ? 2 : 1
            border.color: highlighted ? Theme.controlFocusInk(color, ink) : Theme.chipFillHover
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 8
                AppIcon { entry: tile.modelData; ink: tile.ink }
                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: tile.title
                    elide: Text.ElideRight
                    color: tile.ink
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(12 * FontConfig.scale)
                }
                Rectangle {
                    implicitWidth: 24; implicitHeight: 24; radius: 12
                    color: Theme.tileFill(tile.pinned, false)
                    Text {
                        anchors.centerIn: parent
                        text: tile.pinned ? "✓" : "+"
                        color: Theme.tileInk(tile.pinned, false, false, parent.color)
                        font.pixelSize: 16
                    }
                }
            }
            ToolTip.visible: hit.containsMouse
            ToolTip.delay: 450
            ToolTip.text: tile.title + " · " + (tile.pinned ? I18n.t("Убрать из дока", "Remove from dock")
                                                           : I18n.t("Добавить в док", "Add to dock"))
            MouseArea {
                id: hit
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tile.activate()
            }
        }
    }
    SmallAction {
        id: more
        width: parent.width
        visible: !picker.orderView && picker.catalog.length > picker.catalogLimit
        label: I18n.t("Показать ещё", "Show more") + " · " + Math.min(48, picker.catalog.length - picker.catalogLimit)
        onTriggered: {
            const first = picker.catalogLimit
            picker.catalogLimit += 48
            if (picker.nav.focused)
                Qt.callLater(() => picker.focusControl(catalogGrid.itemAt(first)))
        }
    }
    Text {
        id: emptyText
        visible: picker.orderView ? !picker.pins.length : !picker.catalog.length
        width: parent.width
        text: picker.orderView ? I18n.t("Док пуст. Добавьте приложение из каталога; пока в доке остаётся кнопка запуска.",
                                        "Your dock is empty. Add an app from the catalog; the launcher stays in the dock.")
            : search.text.trim() ? I18n.t("Ничего не найдено. Попробуйте другое название или ID.",
                                           "No matches. Try another name or desktop ID.")
                                 : I18n.t("Нет доступных приложений.", "No applications available.")
        color: Theme.fgMuted
        font.family: FontConfig.family
        font.pixelSize: Math.round(11 * FontConfig.scale)
        wrapMode: Text.Wrap
    }

    component AppIcon: Item {
        required property var entry
        required property color ink
        Layout.preferredWidth: 26
        Layout.preferredHeight: 26
        readonly property string icon: String(entry?.icon || "")
        IconImage {
            id: image
            anchors.fill: parent
            // The unchecked provider can return a *successful* checkerboard
            // image when a named icon does not exist in the current theme.
            source: !parent.icon ? "" : parent.icon.startsWith("/") ? "file://" + parent.icon
                : parent.icon.startsWith("file://") ? parent.icon : Quickshell.iconPath(parent.icon, true)
            asynchronous: true
            visible: String(source) !== "" && status === Image.Ready
        }
        Text {
            id: initial
            anchors.centerIn: parent
            visible: !image.visible
            text: String(parent.entry?.name || "?").charAt(0)
            color: parent.ink
            font.family: FontConfig.family
            font.bold: true
            font.pixelSize: 15
        }
    }
    component SmallAction: Rectangle {
        id: action
        required property string label
        property string description: label
        property bool selected: false
        readonly property bool highlighted: !!picker.nav?.focused
            && picker.nav.itemAt(picker.page.cc.contentFocusIndex) === action
        readonly property color ink: Theme.tileInk(selected, mouse.containsMouse, false, color)
        signal triggered()
        function activate() { if (enabled) triggered() }
        implicitHeight: Math.max(40, Math.round(29 * FontConfig.scale))
        implicitWidth: Math.max(40, 30 * FontConfig.scale)
        radius: Math.min(12, Theme.tileRadius)
        color: Theme.tileFill(selected, mouse.containsMouse)
        border.width: highlighted ? 2 : 1
        border.color: highlighted ? Theme.controlFocusInk(color, ink) : Theme.chipFillHover
        opacity: enabled ? 1 : Theme.disabledOpacity
        Accessible.role: Accessible.Button
        Accessible.name: description
        Accessible.onPressAction: activate()
        ToolTip.visible: mouse.containsMouse && description !== label
        ToolTip.delay: 450
        ToolTip.text: description
        Text {
            anchors.centerIn: parent
            width: parent.width - 6
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: action.label
            font.family: FontConfig.family
            font.pixelSize: Math.round((action.label.length === 1 ? 17 : 12) * FontConfig.scale)
            font.bold: action.selected
            color: action.ink
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: action.activate()
        }
    }
}
