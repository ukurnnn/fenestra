pragma ComponentBehavior: Bound
import QtQuick
import ".."

Rectangle {
    id: tile

    property string corner: "top-left"
    property bool active: false
    property bool keyboardFocused: false
    readonly property bool hovered: cornerMouse.containsMouse
    readonly property color ink: Theme.tileInk(active, hovered, false, color)

    Accessible.role: Accessible.Button
    Accessible.name: label(corner)
    Accessible.onPressAction: tile.clicked()

    signal clicked()

    function label(c) {
        if (c === "top-left") return I18n.t("Сверху слева", "Top left")
        if (c === "top-right") return I18n.t("Сверху справа", "Top right")
        if (c === "bottom-left") return I18n.t("Снизу слева", "Bottom left")
        if (c === "bottom-right") return I18n.t("Снизу справа", "Bottom right")
        return c
    }

    implicitHeight: legend.implicitHeight + 16
    radius: Theme.tileRadius
    color: Theme.tileFill(tile.active, tile.hovered)
    border.color: tile.keyboardFocused ? Theme.controlFocusInk(tile.color, tile.ink) : (tile.active ? Theme.accent : Theme.chipFillHover)
    border.width: tile.keyboardFocused ? Theme.focusWidth : (Theme.materialActive ? 0 : 1)

    Behavior on color { enabled: !Theme.glassEnabled; ColorAnimation { duration: Theme.motionFeedback } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

    Column {
        id: legend
        anchors.centerIn: parent
        width: Math.max(1, tile.width - 16)
        spacing: 6

        // Fixed artwork, scalable type: the two participate in the same
        // layout, so a wrapped caption cannot overlap the screen diagram.
        Rectangle {
            width: Math.min(46, legend.width)
            height: 30
            radius: 5
            anchors.horizontalCenter: parent.horizontalCenter
            color: "transparent"
            border.color: tile.ink

            Rectangle {
                width: 14; height: 9; radius: 2
                x: tile.corner.endsWith("right") ? parent.width - width - 4 : 4
                y: tile.corner.startsWith("bottom") ? parent.height - height - 4 : 4
                color: tile.ink
                Behavior on x { NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.InOutQuad } }
                Behavior on y { NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.InOutQuad } }
            }
        }

        Text {
            width: parent.width
            text: tile.label(tile.corner)
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: tile.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round(10 * FontConfig.scale)
        }
    }

    MouseArea {
        id: cornerMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
