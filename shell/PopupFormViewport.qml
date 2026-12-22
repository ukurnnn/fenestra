import QtQuick
import QtQuick.Controls

// A clipped form must scroll with keyboard focus as well as a wheel/touch drag.
// This also handles a window or font-size change while a field is focused.
Flickable {
    id: view
    clip: true
    contentWidth: width
    flickableDirection: Flickable.VerticalFlick
    boundsBehavior: Flickable.StopAtBounds
    function revealFocus() {
        if (!visible || height <= 0 || contentHeight <= height) return
        const item = view.Window.window?.activeFocusItem
        for (let node = item; node; node = node.parent) {
            if (node !== contentItem) continue
            const rect = item.mapToItem(contentItem, 0, 0, item.width, item.height)
            if (rect.y < contentY) contentY = Math.max(0, rect.y)
            else if (rect.y + rect.height > contentY + height)
                contentY = Math.min(contentHeight - height, rect.y + rect.height - height)
            return
        }
    }
    Connections {
        target: view.visible ? view.Window.window : null
        function onActiveFocusItemChanged() { view.revealFocus() }
    }
    onVisibleChanged: if (visible) { contentY = 0; Qt.callLater(revealFocus) }
    onHeightChanged: if (visible) Qt.callLater(revealFocus)
    onContentHeightChanged: if (visible) Qt.callLater(revealFocus)
    ScrollBar.vertical: ScrollBar { policy: view.contentHeight > view.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
}
