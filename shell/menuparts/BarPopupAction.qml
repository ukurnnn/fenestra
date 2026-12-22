import QtQuick
import ".."

// Preserve pointer behavior while exposing the exact same action to Tab,
// keyboard and assistive clients. Keep tabbed rows inside a clipped viewport.
MouseArea {
    id: action
    required property string label
    signal triggered()
    anchors.fill: parent
    hoverEnabled: true
    activeFocusOnTab: enabled && visible
    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

    function trigger() { if (enabled && visible) triggered() }
    onClicked: trigger()
    Keys.onReturnPressed: event => { if (!event.isAutoRepeat) trigger() }
    Keys.onEnterPressed: event => { if (!event.isAutoRepeat) trigger() }
    Keys.onSpacePressed: event => { if (!event.isAutoRepeat) trigger() }
    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.onPressAction: trigger()

    onActiveFocusChanged: if (activeFocus) {
        for (let view = parent; view; view = view.parent) {
            if (!(view instanceof Flickable)) continue
            const pt = mapToItem(view.contentItem, 0, 0)
            if (view.contentHeight > view.height) {
                if (pt.y < view.contentY) view.contentY = pt.y
                else if (pt.y + height > view.contentY + view.height)
                    view.contentY = pt.y + height - view.height
            }
            if (view.contentWidth > view.width) {
                if (pt.x < view.contentX) view.contentX = pt.x
                else if (pt.x + width > view.contentX + view.width)
                    view.contentX = pt.x + width - view.width
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: action.activeFocus
        color: "transparent"
        radius: Math.min(8, height / 2)
        border.width: Theme.focusWidth
        border.color: Theme.accent
    }
}
