pragma ComponentBehavior: Bound
import QtQuick
import ".."

Rectangle {
    id: tile

    readonly property bool clearGlass: Theme.controlCenterRefraction
    // Keep dark glyphs legible even with a very dark custom accent.
    readonly property color glassAccent: Qt.tint(Theme.accent, "#90ffffff")
    readonly property color ink: clearGlass
        ? (active ? "#101725" : "#ffffff")
        : (active ? Theme.tileSelectedInk : onAccent ? Theme.accentInk : Theme.fg)
    property string text: ""
    property string subtext: ""
    property string icon: ""
    property int iconPixelSize: 18
    property bool active: false
    property bool keyboardFocused: false
    readonly property bool hovered: tileMouse.containsMouse
    readonly property bool onAccent: tile.active || (tile.hovered && !Theme.materialActive)
    readonly property color highlight: clearGlass
        ? (active ? Theme.glassTint(glassAccent, 0.94) : "#86081321")
        : active ? Theme.tileSelectedFill : Theme.emphasis(false, false, tile.hovered)

    signal clicked()

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.description: subtext
    Accessible.onPressAction: tile.clicked()

    scale: tileMouse.pressed ? Theme.tilePressScale : (hovered ? Theme.tileHoverScale : 1)
    Behavior on scale {
        enabled: tile.visible && Theme.motionEnabled
        SpringAnimation { spring: 5; damping: 0.36; epsilon: 0.0005 }
    }
    radius: Theme.materialActive && active ? height / 2 : Theme.tileRadius
    Behavior on radius {
        enabled: Theme.materialActive && Theme.motionEnabled
        NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic }
    }
    color: (tile.active || tile.hovered) ? tile.highlight : (clearGlass ? "#50081321" : Theme.chipFill)
    border.color: tile.keyboardFocused ? (tile.active ? tile.ink : Theme.accent) : (tile.active ? Theme.accent : Theme.chipFillHover)
    border.width: tile.keyboardFocused ? 2 : (Theme.materialActive ? 0 : 1)

    Behavior on color { enabled: !tile.clearGlass; ColorAnimation { duration: Theme.motionFeedback } }
    Behavior on border.color { enabled: !tile.keyboardFocused; ColorAnimation { duration: Theme.motionFeedback } }

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        visible: Theme.materialActive
        color: tile.ink
        opacity: tileMouse.pressed ? 0.14 : (tile.hovered && tile.active ? 0.08 : 0)
        Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }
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
            color: tile.clearGlass || tile.onAccent ? tile.ink : Theme.fgMuted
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
