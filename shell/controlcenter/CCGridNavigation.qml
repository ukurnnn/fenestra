pragma ComponentBehavior: Bound
import QtQuick

// Groups are rows of controls or models with count, optional columns and itemAt().
// A virtualized ListView can be the last group, after its fixed header.
QtObject {
    id: nav
    required property Item page
    property ListView listView: null
    // A page may use a fixed action bar beside its scrollable editor.
    // Default pages are their own Flickable and keep the original behaviour.
    property Flickable viewport: null
    required property var groups
    readonly property var controller: page.cc
    readonly property bool focused: controller && controller.activePage === page && controller.navZone === "content"
    readonly property var rows: {
        const result = []
        let first = 0
        for (const group of groups) {
            const row = Array.isArray(group)
            const length = row ? group.length : group.count
            const columns = row ? length : Math.max(1, group.columns || 1)
            for (let offset = 0; offset < length; offset += columns) {
                result.push({ first: first + offset, size: Math.min(columns, length - offset),
                              group, offset })
            }
            first += length
        }
        return result
    }
    readonly property int count: rows.length ? rows[rows.length - 1].first + rows[rows.length - 1].size : 0

    function itemAt(index) {
        const row = rows.find(r => index >= r.first && index < r.first + r.size)
        if (!row) return null
        const local = row.offset + index - row.first
        if (row.group === listView) return listView.itemAtIndex(local)
        return Array.isArray(row.group) ? row.group[local] : row.group.itemAt(local)
    }

    function isFocused(group, index) {
        if (!focused) return false
        const first = rows.find(row => row.group === group)
        return !!first && controller.contentFocusIndex === first.first + index
    }

    function move(direction) {
        const index = controller.contentFocusIndex
        const row = rows.findIndex(r => index >= r.first && index < r.first + r.size)
        if (row < 0) return
        const col = index - rows[row].first
        if ((direction === "left" && !col) || (direction === "up" && !row)) {
            controller.navZone = "sidebar"
        } else if (direction === "left") {
            controller.contentFocusIndex--
        } else if (direction === "right") {
            if (col + 1 < rows[row].size) controller.contentFocusIndex++
        } else {
            const next = rows[row + (direction === "up" ? -1 : 1)]
            if (next) controller.contentFocusIndex = next.first + Math.min(col, next.size - 1)
        }
    }

    function reveal() {
        if (!focused || page.height <= 0) return
        if (controller.contentFocusIndex >= count)
            controller.contentFocusIndex = Math.max(0, count - 1)
        if (listView) {
            const index = controller.contentFocusIndex - (count - listView.count)
            if (index >= 0) listView.positionViewAtIndex(index, ListView.Contain)
            return
        }
        const item = itemAt(controller.contentFocusIndex)
        if (!item) return
        const view = viewport || page
        if (viewport) {
            let ancestor = item
            while (ancestor && ancestor !== view) ancestor = ancestor.parent
            if (!ancestor) return  // fixed action already visible; do not jump the editor
        }
        const top = view.contentItem.mapFromItem(item, 0, 0).y
        const bottom = top + item.height
        if (top < view.contentY + 4) view.contentY = Math.max(0, top - 4)
        else if (bottom > view.contentY + view.height - 4)
            view.contentY = Math.min(Math.max(0, view.contentHeight - view.height), bottom - view.height + 4)
    }

    onFocusedChanged: if (focused) Qt.callLater(reveal)
    onRowsChanged: if (focused) Qt.callLater(reveal)
    readonly property Connections focusEvents: Connections {
        target: nav.controller
        function onContentFocusIndexChanged() { nav.reveal() }
    }
    readonly property Connections layoutEvents: Connections {
        target: nav.viewport || nav.page
        function onContentHeightChanged() { if (nav.focused) Qt.callLater(nav.reveal) }
        function onHeightChanged() { if (nav.focused) Qt.callLater(nav.reveal) }
    }
}
