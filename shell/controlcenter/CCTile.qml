pragma ComponentBehavior: Bound
import QtQuick
import ".."

Rectangle {
    id: tile

    readonly property color ink: Theme.tileInk(active, hovered, false, color)
    readonly property color detailInk: Theme.tileInk(active, hovered, true, color)
    property string text: ""
    property string subtext: ""
    property string icon: ""
    property int iconPixelSize: 18
    property bool active: false
    property bool keyboardFocused: false
    property bool hovered: tileMouse.containsMouse

    signal clicked()

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.description: subtext
    Accessible.onPressAction: if (tile.enabled) tile.clicked()
    opacity: enabled ? 1 : Theme.disabledOpacity

    scale: tileMouse.pressed ? Theme.tilePressScale : (hovered ? Theme.tileHoverScale : 1)
    Behavior on scale {
        enabled: tile.visible && tile.enabled && Theme.motionEnabled
        SpringAnimation { spring: Theme.materialMotion ? 7 : 5; damping: Theme.materialMotion ? 0.44 : 0.36; epsilon: 0.0005 }
    }
    radius: Theme.materialMotion && tileMouse.pressed ? Math.min(10, height / 4)
            : Theme.materialActive && active ? height / 2 : Theme.tileRadius
    Behavior on radius {
        enabled: Theme.materialMotion && tile.visible
        NumberAnimation {
            duration: tileMouse.pressed ? Theme.materialFade : Theme.materialFast
            easing.type: tileMouse.pressed ? Easing.OutCubic : Easing.OutBack
            easing.overshoot: 0.85
        }
    }
    color: Theme.tileFill(tile.active, tile.hovered)
    border.color: tile.keyboardFocused ? (tile.active ? tile.ink : Theme.accent) : (tile.active ? Theme.accent : Theme.chipFillHover)
    border.width: tile.keyboardFocused ? Theme.focusWidth : (Theme.materialActive ? 0 : 1)

    Behavior on color { enabled: !Theme.glassEnabled; ColorAnimation { duration: Theme.motionFeedback } }
    Behavior on border.color { enabled: !tile.keyboardFocused; ColorAnimation { duration: Theme.motionFeedback } }

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        visible: Theme.materialActive
        color: tile.ink
        opacity: tileMouse.pressed ? (Theme.materialMotion ? 0.05 : 0.14) : (tile.hovered && tile.active ? 0.08 : 0)
        Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }
    }

    MaterialPress {
        surface: tile
        input: tileMouse
        ink: tile.ink
    }

    Column {
        anchors.centerIn: parent
        width: parent.width - 16
        spacing: 4

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: tile.icon
            visible: tile.icon !== ""
            color: tile.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round((tile.iconPixelSize) * FontConfig.scale)}

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: tile.text
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            color: tile.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round((11) * FontConfig.scale)}

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: tile.subtext
            visible: tile.subtext !== ""
            wrapMode: Text.Wrap
            maximumLineCount: 1
            elide: Text.ElideRight
            color: tile.detailInk
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)}
    }

    MouseArea {
        id: tileMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
