pragma ComponentBehavior: Bound
import QtQuick
import ".."

Rectangle {
    id: tile

    property string corner: "top-left"
    property bool active: false
    property bool keyboardFocused: false
    readonly property bool hovered: cornerMouse.containsMouse
    readonly property bool onAccent: tile.active || tile.keyboardFocused || (tile.hovered && !Theme.materialActive)
    readonly property color highlight: Theme.emphasis(tile.active, tile.keyboardFocused, tile.hovered)

    signal clicked()

    function label(c) {
        if (c === "top-left") return I18n.t("Сверху слева", "Top left")
        if (c === "top-right") return I18n.t("Сверху справа", "Top right")
        if (c === "bottom-left") return I18n.t("Снизу слева", "Bottom left")
        if (c === "bottom-right") return I18n.t("Снизу справа", "Bottom right")
        return c
    }

    radius: 14
    color: tile.onAccent ? tile.highlight : Theme.chipFill
    border.color: tile.keyboardFocused ? Theme.accent2 : (tile.active ? Theme.accent : Theme.chipFillHover)
    border.width: tile.keyboardFocused ? 2 : 1

    Behavior on color { ColorAnimation { duration: Theme.motionDuration(140) } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionDuration(140) } }

    // Mini screen diagram: the small block marks the corner being selected.
    Rectangle {
        id: miniScreen
        width: 46
        height: 30
        radius: 5
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 8
        color: tile.onAccent ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.92) : Theme.bg
        border.color: tile.onAccent ? Theme.bg : Theme.chipFillHover
        border.width: 1

        Rectangle {
            width: 14
            height: 9
            radius: 2
            x: tile.corner.endsWith("right") ? parent.width - width - 4 : 4
            y: tile.corner.startsWith("bottom") ? parent.height - height - 4 : 4
            color: tile.onAccent ? Theme.bg : Theme.accent
            Behavior on x { NumberAnimation { duration: Theme.motionDuration(140); easing.type: Easing.InOutQuad } }
            Behavior on y { NumberAnimation { duration: Theme.motionDuration(140); easing.type: Easing.InOutQuad } }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        text: tile.label(tile.corner)
        color: tile.onAccent ? Theme.accentInk : Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round((10) * FontConfig.scale)}

    MouseArea {
        id: cornerMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
