pragma ComponentBehavior: Bound
import QtQuick
import ".."

Rectangle {
    id: tile

    property string corner: "top-left"
    property bool active: false
    property bool keyboardFocused: false
    readonly property bool hovered: cornerMouse.containsMouse
    readonly property bool motion: visible && enabled && Theme.motionEnabled && (!Window.window || Window.window.visible)
    readonly property bool down: enabled && (cornerMouse.containsPress || keyPress.running)
    readonly property real contentScale: motion
        ? 1 - (1 - Theme.tilePressScale) * pressMotion.value + (Theme.tileHoverScale - 1) * hoverMotion.value * (1 - pressMotion.value)
        : 1
    Timer { id: keyPress; interval: Theme.materialMotion ? Theme.materialFade : Math.round(Theme.motionFeedback / 2) }
    onMotionChanged: if (!motion) keyPress.stop()
    function activate() { if (enabled) { if (motion) keyPress.restart(); clicked() } }
    CCMotionValue {
        id: pressMotion
        targetValue: tile.down ? 1 : 0
        animate: tile.motion
        duration: tile.down ? Theme.materialMotion ? Theme.materialFade : Math.round(Theme.motionFeedback / 2)
            : Theme.materialMotion ? Theme.materialFast : Theme.motionFeedback
    }
    CCMotionValue {
        id: hoverMotion
        targetValue: tile.hovered && tile.enabled ? 1 : 0
        animate: tile.motion
        duration: Theme.motionFeedback
    }
    readonly property color ink: Theme.tileInk(active, hovered, false, color)

    Accessible.role: Accessible.Button
    Accessible.name: label(corner)
    Accessible.onPressAction: tile.activate()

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
    color: fillMotion.value
    CCMotionColor {
        id: fillMotion
        targetValue: Theme.tileFill(tile.active, tile.hovered)
        animate: tile.motion && !Theme.glassEnabled
        duration: Theme.motionFeedback
    }
    border.color: tile.keyboardFocused ? Theme.controlFocusInk(tile.color, tile.ink) : (tile.active ? Theme.accent : Theme.chipFillHover)
    border.width: tile.keyboardFocused ? Theme.focusWidth : (Theme.materialActive ? 0 : 1)


    MaterialPress { surface: tile; input: cornerMouse; keyboardPress: keyPress.running; ink: tile.ink }

    Column {
        id: legend
        scale: tile.contentScale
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
                Behavior on x { enabled: tile.motion; NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.InOutQuad } }
                Behavior on y { enabled: tile.motion; NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.InOutQuad } }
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
