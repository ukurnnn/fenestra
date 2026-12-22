pragma ComponentBehavior: Bound
import QtQuick
import ".."

Rectangle {
    id: result
    required property string title
    required property string detail
    required property bool selected
    property bool hovered: mouse.containsMouse
    readonly property bool motion: visible && enabled && Theme.motionEnabled && (!Window.window || Window.window.visible)
    readonly property color ink: Theme.tileInk(selected, hovered, false, color)
    readonly property color detailInk: Theme.tileInk(selected, hovered, true, color)
    signal activated()
    signal pointed()

    implicitHeight: Math.max(44, labels.implicitHeight + 12)
    radius: Theme.materialActive ? Math.min(16, height / 3) : Theme.glassEnabled ? 10 : 7
    color: Theme.tileFill(selected, hovered)
    border.color: selected ? Theme.accent : Theme.glassEnabled ? Theme.glassBorder : Theme.surface1
    border.width: selected ? 2 : 1
    Behavior on color { enabled: result.motion && !Theme.glassEnabled; ColorAnimation { duration: Theme.motionFeedback } }
    Accessible.role: Accessible.ListItem
    Accessible.name: title
    Accessible.description: detail
    Accessible.selected: selected
    Accessible.onPressAction: if (result.enabled) result.activated()

    // Show which result Enter will open even when the pointer rests on another
    // row. The line grows from its center without relaying out a long label.
    property real selection: selected ? 1 : 0
    Behavior on selection {
        enabled: result.motion && (Theme.materialActive || Theme.glassEnabled)
        NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic }
    }
    Rectangle {
        readonly property real progress: result.motion ? result.selection : (result.selected ? 1 : 0)
        visible: (Theme.materialActive || Theme.glassEnabled) && progress > 0
        anchors.right: parent.right
        anchors.rightMargin: 5
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.materialActive ? 3 : 2
        height: Math.min(18, result.height * 0.42) * progress
        radius: width / 2
        color: result.ink
    }

    MaterialPress { surface: result; input: mouse; ink: result.ink }

    Column {
        id: labels
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 10
        anchors.rightMargin: 12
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
        onPositionChanged: if (!result.selected) result.pointed()
        onClicked: result.activated()
    }
}
