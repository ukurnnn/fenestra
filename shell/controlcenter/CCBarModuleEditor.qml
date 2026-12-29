pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."

// All positions below use the order seen on screen, including hidden modules.
// BarConfig stores the horizontal end section edge-first, the vertical rail in reading order.
Column {
    id: editor
    required property Flickable viewport
    required property CCGridNavigation navigation
    property var output: null
    readonly property var bar: output ? MonitorLayouts.settings(output, "bar") : BarConfig
    readonly property var order: bar.moduleOrder
    readonly property string edge: output ? bar.position : BarConfig.effectivePosition
    readonly property bool vertical: edge === "left" || edge === "right"
    function sectionLabel(s) { return BarConfig.sectionLabel(s, vertical) }
    function toggleModule(id) {
        const hidden = bar.hiddenModules
        if (!output) BarConfig.setModuleHidden(id, !hidden.includes(id))
        else MonitorLayouts.patch(output, "bar", {
            hiddenModules:hidden.includes(id) ? hidden.filter(m => m !== id) : hidden.concat(id)
        })
    }
    readonly property var lanes: [startLane, middleLane, endLane]
    readonly property var navigationGroups: [startLane, middleLane, endLane, editActions, sectionActions]
    readonly property int tileHeight: Math.max(38, Math.ceil(33 * FontConfig.scale))
    readonly property int tileGap: 6
    property string selected: "workspaces"
    readonly property var selectionLane: lanes.find(group => group.ids.includes(selected)) || null
    readonly property int selectionIndex: selectionLane ? selectionLane.ids.indexOf(selected) : -1
    property string armed: ""
    property string dragged: ""
    property point pressInScene
    property point cursorInScene
    property point pointer
    property var targetLane: null
    property int targetSlot: -1
    // A row boundary can be displayed either before the next row or after the
    // previous one. Preserve the edge actually under the pointer.
    property int targetMarkerIndex: 0
    property bool targetMarkerAfter: false
    spacing: 6
    objectName: "barModuleEditor"

    function reverseSection(section) {
        return section === "right" && !vertical
    }
    function moveTo(id, lane, visualSlot) {
        if (!lane) return false
        const slot = reverseSection(lane.section) ? lane.count - visualSlot : visualSlot
        if (!output) return BarConfig.moveModuleAt(id, lane.section, slot)
        const next = BarConfig.reordered(order, id, lane.section, slot)
        if (!next) return false
        MonitorLayouts.patch(output, "bar", {moduleOrder:next})
        return true
    }
    function cancel() {
        armed = ""; dragged = ""; targetLane = null; targetSlot = -1
        targetMarkerIndex = 0; targetMarkerAfter = false
    }
    function arm(id, surface, x, y) {
        cancel()
        selected = id
        viewport.cancelFlick()
        armed = id
        pressInScene = surface.mapToItem(null, x, y)
        cursorInScene = pressInScene
    }
    function track(id, surface, x, y) {
        if (armed !== id) return
        cursorInScene = surface.mapToItem(null, x, y)
        if (!dragged && Math.hypot(cursorInScene.x - pressInScene.x, cursorInScene.y - pressInScene.y) >= Qt.styleHints.startDragDistance)
            dragged = id
        if (dragged) updateTarget()
    }
    function updateTarget() {
        pointer = viewport.mapFromItem(null, cursorInScene.x, cursorInScene.y)
        let lane = null, insertion = null
        if (pointer.x >= 0 && pointer.x < viewport.width && pointer.y >= 0 && pointer.y < viewport.height) {
            for (const candidate of lanes) {
                const p = candidate.mapFromItem(viewport, pointer.x, pointer.y)
                if (p.x < 0 || p.y < 0 || p.x >= candidate.width || p.y >= candidate.height) continue
                lane = candidate
                insertion = lane.insertionAt(p.x, p.y)
                break
            }
        }
        targetLane = lane
        targetSlot = insertion?.slot ?? -1
        targetMarkerIndex = insertion?.index ?? 0
        targetMarkerAfter = insertion?.after ?? false
    }
    function release(id, surface, x, y) {
        if (armed !== id) return
        track(id, surface, x, y)
        const module = dragged, lane = targetLane, slot = targetSlot
        cancel() // Changing the model can destroy the tile that owned the pointer.
        if (module && lane) moveTo(module, lane, slot)
    }
    onVisibleChanged: if (!visible) cancel()
    Connections {
        target: editor.viewport
        function onWidthChanged() { editor.cancel() }
        // The CC animates the viewport height while opening or scaling. This
        // changes its clipping, not chip order. Preserve a grab at the same
        // scene position; a width reflow or actual order change still cancels.
        function onHeightChanged() { if (editor.dragged) editor.updateTarget() }
    }
    onOrderChanged: cancel()
    onEdgeChanged: cancel()
    onOutputChanged: cancel()
    Timer {
        interval: 20
        repeat: true
        running: editor.dragged !== ""
        onTriggered: {
            // The centered panel can move under a stationary pointer.
            editor.updateTarget()
            const view = editor.viewport, p = editor.pointer
            if (p.x < 0 || p.x >= view.width || p.y < 0 || p.y >= view.height) return
            const edge = Math.min(42, view.height / 5)
            const overlap = p.y < edge ? p.y - edge : p.y > view.height - edge ? p.y - (view.height-edge) : 0
            if (!overlap) return
            const y = Math.max(0, Math.min(view.contentHeight - view.height, view.contentY + overlap * 0.32))
            if (y !== view.contentY) { view.contentY = y; editor.updateTarget() }
        }
    }

    component Label: Text {
        color: Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
        verticalAlignment: Text.AlignVCenter
    }
    // Keep the grabbed module identifiable after edge scrolling takes the source
    // out of view. This is a paint-only sibling of the scrolling content.
    Rectangle {
        id: carry
        parent: editor.viewport.contentItem
        z: 8
        visible: editor.visible && editor.dragged !== ""
        width: Math.min(editor.viewport.width, carriedLabel.implicitWidth + 18)
        height: carriedLabel.implicitHeight + 10
        x: editor.viewport.contentX + Math.max(0, Math.min(editor.viewport.width - width, editor.pointer.x + 14))
        y: editor.viewport.contentY + (editor.pointer.y + 16 + height < editor.viewport.height
                ? editor.pointer.y + 16 : Math.max(0, editor.pointer.y - height - 12))
        radius: 7
        color: Theme.accent
        Label {
            id: carriedLabel
            anchors.centerIn: parent
            width: parent.width - 12
            text: BarConfig.moduleMeta[editor.dragged]?.name || ""
            color: Theme.readableInk(Theme.accentInk, Theme.accent)
            font.bold: true
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
        }
    }
    Label {
        width: parent.width
        text: I18n.t("Модули бара", "Bar modules")
        font.bold: true
        font.pixelSize: Math.round(15 * FontConfig.scale)
    }
    Label {
        width: parent.width
        color: Theme.fgMuted
        text: I18n.t("Зажми любой блок и перетащи на нужное место. Щелчок выбирает блок для кнопок внизу.",
                     "Drag any block to the desired position. Click to select a block for the controls below.")
        wrapMode: Text.Wrap
        bottomPadding: 3
    }

    component Lane: Rectangle {
        id: lane
        required property string section
        readonly property var ids: {
            const items = (editor.order[section] || []).slice()
            return editor.reverseSection(section) ? items.reverse() : items
        }
        readonly property int count: ids.length
        readonly property int columns: Math.max(1, Math.floor((width - 16 + editor.tileGap)
                    / (Math.round(153 * FontConfig.scale) + editor.tileGap)))
        readonly property real cell: Math.max(1, (width - 16 - (columns - 1) * editor.tileGap) / columns)
        readonly property real chipsY: laneTitle.y + laneTitle.height + 5
        width: editor.width
        height: chipsY + Math.max(1, Math.ceil(count / columns)) * (editor.tileHeight + editor.tileGap) + 2
        radius: 11
        color: Theme.glassPanelSoft
        border.color: editor.targetLane === lane ? Theme.accent : Theme.chipFillHover
        border.width: editor.targetLane === lane ? 2 : 1
        function itemAt(i) { return chips.itemAt(i) }
        function insertionAt(x, y) {
            if (!count || y < chipsY) return {slot: 0, index: 0, after: false}
            const row = Math.min(Math.ceil(count / columns) - 1, Math.floor((y-chipsY)/(editor.tileHeight + editor.tileGap)))
            const end = Math.min(count, (row + 1) * columns)
            for (let idx = row * columns; idx < end; idx++) {
                const chip = chips.itemAt(idx)
                if (chip && x < chip.x + cell/2) return {slot: idx, index: idx, after: false}
            }
            return {slot: end, index: end - 1, after: true}
        }

        Label {
            id: laneTitle
            x: 8; y: 6; width: lane.width - 16
            text: editor.sectionLabel(lane.section)
            font.bold: true
            color: Theme.fgMuted
        }
        Label {
            visible: lane.count === 0
            x: 12; y: lane.chipsY
            width: lane.width - 24; height: editor.tileHeight
            text: I18n.t("Перетащи блок сюда", "Drop a block here")
            color: Theme.fgMuted
        }
        Repeater {
            id: chips
            model: lane.ids
            delegate: Rectangle {
                id: chip
                required property string modelData
                required property int index
                readonly property bool chosen: editor.selected === modelData
                readonly property bool focusedByNav: editor.navigation.isFocused(lane, index)
                readonly property bool concealed: editor.bar.hiddenModules.includes(modelData)
                readonly property var meta: BarConfig.moduleMeta[modelData]
                readonly property color ink: Theme.tileInk(chosen, pad.containsMouse, false, color)
                // The grip is a visual affordance, not a separate hit target.
                readonly property Item gripArea: grip
                objectName: "barModule-" + modelData
                x: 8 + (index % lane.columns) * (lane.cell + editor.tileGap)
                y: lane.chipsY + Math.floor(index / lane.columns) * (editor.tileHeight + editor.tileGap)
                width: lane.cell; height: editor.tileHeight
                color: Theme.tileFill(chosen, pad.containsMouse)
                radius: 7
                border.width: focusedByNav ? Theme.focusWidth : 1
                border.color: focusedByNav ? Theme.controlFocusInk(color, ink) : chosen ? Theme.accent : Theme.chipFillHover
                opacity: editor.dragged === modelData ? 0.5 : 1
                function activate() { editor.selected = modelData }
                Accessible.role: Accessible.Button
                Accessible.name: meta?.name || modelData
                Accessible.description: concealed ? I18n.t("Скрыт на баре", "Hidden on bar") : ""
                Accessible.onPressAction: activate()
                Row {
                    anchors.left: grip.right
                    anchors.right: parent.right
                    anchors.rightMargin: 5
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Label {
                        id: symbol
                        text: chip.concealed ? "◌" : chip.meta?.icon || ""
                        color: chip.ink
                        font.pixelSize: Math.round(14 * FontConfig.scale)
                    }
                    Label {
                        width: Math.max(1, parent.width - symbol.width - parent.spacing)
                        text: chip.meta?.name || chip.modelData
                        color: chip.ink
                        font.strikeout: chip.concealed
                        elide: Text.ElideRight
                    }
                }
                Item {
                    id: grip
                    width: Math.min(chip.width/3, Math.round(32 * FontConfig.scale))
                    height: parent.height
                    Grid {
                        anchors.centerIn: parent
                        columns: 2; spacing: 2
                        Repeater {
                            model: 6
                            Rectangle { width: 3; height: 3; radius: 1.5; color: chip.ink }
                        }
                    }
                }
                // One grab owner for the entire surface. A release before
                // the platform's drag threshold leaves the selection intact.
                MouseArea {
                    id: pad
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    preventStealing: true
                    scrollGestureEnabled: false
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: mouse => editor.arm(chip.modelData, pad, mouse.x, mouse.y)
                    onPositionChanged: mouse => { if (pressed) editor.track(chip.modelData, pad, mouse.x, mouse.y) }
                    onReleased: mouse => editor.release(chip.modelData, pad, mouse.x, mouse.y)
                    onCanceled: if (editor.armed === chip.modelData) editor.cancel()
                }
            }
        }
        Rectangle {
            visible: editor.targetLane === lane && editor.targetSlot >= 0
            readonly property int idx: Math.max(0, editor.targetMarkerIndex)
            x: Math.min(lane.width - width - 2, Math.max(3, 8 + (idx % lane.columns) * (lane.cell + editor.tileGap)
                        + (editor.targetMarkerAfter ? lane.cell + 1 : -4)))
            y: lane.chipsY + Math.floor(idx / lane.columns) * (editor.tileHeight + editor.tileGap)
            width: 4; height: editor.tileHeight
            radius: 2; color: Theme.accent; z: 2
        }
    }
    Lane { id: startLane; section: "left" }
    Lane { id: middleLane; section: "center" }
    Lane { id: endLane; section: "right" }

    Label {
        topPadding: 4
        width: parent.width
        font.bold: true
        text: I18n.t("Выбран блок: ", "Selected block: ") + (BarConfig.moduleMeta[editor.selected]?.name || "")
        wrapMode: Text.Wrap
    }

    component Buttons: CCTileGrid {
        id: buttons
        width: editor.width
        height: implicitHeight
        minTileWidth: Math.round(105 * FontConfig.scale)
        maxTileWidth: Math.round(160 * FontConfig.scale)
        tileHeight: Math.round(40 * FontConfig.scale)
        spacing: 5
        signal choose(string key)
        tileDelegate: CCTile {
            required property var modelData
            required property int index
            width: buttons.tileWidth
            height: buttons.tileHeight
            // GridLayout uses implicit sizes, not an imperative width or height.
            Layout.preferredWidth: buttons.tileWidth
            Layout.preferredHeight: buttons.tileHeight
            enabled: modelData.allowed
            text: modelData.label
            keyboardFocused: editor.navigation.isFocused(buttons, index)
            onClicked: buttons.choose(modelData.key)
        }
    }
    Buttons {
        id: editActions
        model: [
            {key: "prev", label: I18n.t("Раньше", "Earlier"), allowed: editor.selectionIndex > 0},
            {key: "next", label: I18n.t("Позже", "Later"), allowed: !!editor.selectionLane && editor.selectionIndex < editor.selectionLane.count - 1},
            {key: "visibility", label: editor.bar.hiddenModules.includes(editor.selected) ? I18n.t("Показать", "Show") : I18n.t("Скрыть", "Hide"), allowed: !!editor.selectionLane}
        ]
        onChoose: key => {
            if (key === "visibility") editor.toggleModule(editor.selected)
            else editor.moveTo(editor.selected, editor.selectionLane, editor.selectionIndex + (key === "prev" ? -1 : 2))
        }
    }
    Buttons {
        id: sectionActions
        model: editor.lanes.map(lane => ({
            key: lane.section,
            label: I18n.t("В секцию: ", "To: ") + editor.sectionLabel(lane.section),
            allowed: !!editor.selectionLane && editor.selectionLane !== lane
        }))
        onChoose: key => {
            const lane = editor.lanes.find(group => group.section === key)
            if (lane) editor.moveTo(editor.selected, lane, lane.count)
        }
    }
}
