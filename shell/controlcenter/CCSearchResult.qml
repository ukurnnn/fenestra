pragma ComponentBehavior: Bound
import QtQuick
import ".."

Rectangle {
    id: result
    required property string title
    required property string detail
    required property bool selected
    property bool hovered: mouse.containsMouse
    readonly property color ink: Theme.tileInk(selected, hovered, false, color)
    readonly property color detailInk: Theme.tileInk(selected, hovered, true, color)
    signal activated()
    signal pointed()

    implicitHeight: Math.max(44, labels.implicitHeight + 12)
    radius: 10
    color: Theme.tileFill(selected, hovered)
    border.color: selected ? Theme.accent : Theme.glassEnabled ? Theme.glassBorder : Theme.surface1
    border.width: selected ? 2 : 1
    Accessible.role: Accessible.ListItem
    Accessible.name: title
    Accessible.description: detail
    Accessible.selected: selected
    Accessible.onPressAction: result.activated()

    Column {
        id: labels
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 10
        anchors.rightMargin: 8
        spacing: 2

        Text {
            width: parent.width
            text: result.title
            color: result.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round(11 * FontConfig.scale)
            font.bold: true
            wrapMode: Text.Wrap
        }
        Text {
            width: parent.width
            text: result.detail
            color: result.detailInk
            font.family: FontConfig.family
            font.pixelSize: Math.round(9 * FontConfig.scale)
            wrapMode: Text.Wrap
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: result.pointed()
        onClicked: result.activated()
    }
}
