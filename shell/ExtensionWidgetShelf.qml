pragma ComponentBehavior: Bound
import QtQuick
import "."

Column {
    id: shelf
    required property var widgets
    readonly property alias count: repeater.count
    function itemAt(index) { return repeater.itemAt(index) }
    spacing: 6
    Repeater {
        id: repeater
        model: shelf.widgets
        delegate: ExtensionWidgetCard {
            required property var modelData
            widget: modelData
            width: shelf.width
            height: implicitHeight
        }
    }
}
