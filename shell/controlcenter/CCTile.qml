pragma ComponentBehavior: Bound
import QtQuick
import ".."

Rectangle {
    id: tile

    readonly property bool clearGlass: Theme.controlCenterRefraction
    readonly property bool selected: active || keyboardFocused
    // Keep dark glyphs legible even with a very dark custom accent.
    readonly property color glassAccent: Qt.tint(Theme.accent, "#90ffffff")
    readonly property color ink: clearGlass
        ? (selected ? "#101725" : "#ffffff")
        : (onAccent ? Theme.accentInk : Theme.fg)
    property string text: ""
    property string subtext: ""
    property string icon: ""
    property int iconPixelSize: 18
    property bool active: false
    property bool keyboardFocused: false
    readonly property bool hovered: tileMouse.containsMouse
    readonly property bool onAccent: tile.active || tile.keyboardFocused || (tile.hovered && !Theme.materialActive)
    readonly property color highlight: clearGlass
        ? (selected ? Theme.glassTint(glassAccent, 0.94) : "#86081321")
        : Theme.emphasis(tile.active, tile.keyboardFocused, tile.hovered)

    signal clicked()
    Accessible.role: Accessible.Button
    Accessible.name: tile.text
    Accessible.description: tile.subtext
    Accessible.selected: tile.active
    Accessible.onPressAction: tile.clicked()

    scale: Theme.reducedMotion ? 1 : (tileMouse.pressed ? 0.956 : (hovered ? 1.014 : 1))
    Behavior on scale {
        enabled: tile.visible && !Theme.reducedMotion && Theme.sheenEnabled
        SpringAnimation { spring: 5; damping: 0.36; epsilon: 0.0005 }
    }
    radius: Theme.tileRadius(height, selected)
    Behavior on radius {
        enabled: Theme.materialActive && !Theme.reducedMotion && Theme.sheenEnabled
        NumberAnimation { duration: Theme.motionFade; easing.type: Easing.OutCubic }
    }
    color: (tile.selected || tile.hovered) ? tile.highlight : (clearGlass ? "#50081321" : Theme.chipFill)
    border.color: tile.keyboardFocused ? Theme.accent2 : (tile.active ? Theme.accent : Theme.chipFillHover)
    border.width: tile.keyboardFocused ? 2 : (Theme.materialActive ? 0 : 1)

    Behavior on color { enabled: !tile.clearGlass; ColorAnimation { duration: Theme.motionDuration(140) } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionDuration(140) } }

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        visible: Theme.materialActive
        color: tile.ink
        opacity: tileMouse.pressed ? 0.14 : (tile.hovered && tile.selected ? 0.08 : 0)
        Behavior on opacity { NumberAnimation { duration: Theme.motionDuration(100) } }
    }

    Column {
        anchors.centerIn: parent
        width: parent.width - 2 * Theme.tileInset
        spacing: Theme.tileContentGap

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
