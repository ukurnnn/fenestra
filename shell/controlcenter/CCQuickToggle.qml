pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import ".."

// The persistent settings shortcuts are deliberately denser than page tiles.
// At narrow widths the whole control remains clickable, with icon + tooltip.
Rectangle {
    id: tile
    property string icon: ""
    property string text: ""
    property string fullLabel: text
    property bool active: false
    property bool checkable: true
    readonly property color ink: Theme.tileInk(active, mouse.containsMouse, false, color)
    readonly property bool motion: visible && enabled && Theme.motionEnabled && (!Window.window || Window.window.visible)
    readonly property bool down: enabled && (mouse.containsPress || keyPress.running)
    readonly property real restingRadius: Theme.materialActive && active ? height / 2 : Math.min(Theme.tileRadius, height / 2)
    readonly property real contentScale: !motion ? 1
        : 1 - (1 - Theme.tilePressScale) * feedback.value
            + (Theme.tileHoverScale - 1) * hoverFeedback.value * (1 - feedback.value)
    signal clicked()
    function activate() {
        if (!enabled) return
        if (motion) keyPress.restart()
        clicked()
    }
    Timer { id: keyPress; interval: Theme.materialMotion ? Theme.materialFade : Math.round(Theme.motionFeedback / 2) }
    onMotionChanged: if (!motion) keyPress.stop()
    CCMotionValue {
        id: feedback
        targetValue: tile.down ? 1 : 0
        animate: tile.motion
        duration: tile.down ? Theme.materialMotion ? Theme.materialFade : Math.round(Theme.motionFeedback / 2)
            : Theme.materialMotion ? Theme.materialFast : Theme.motionFeedback
    }
    CCMotionValue {
        id: hoverFeedback
        targetValue: mouse.containsMouse && tile.enabled ? 1 : 0
        animate: tile.motion
        duration: Theme.motionFeedback
    }
    CCMotionValue {
        id: shapeFeedback
        targetValue: tile.restingRadius
        animate: tile.motion && Theme.materialActive
        duration: Theme.materialFast
        range: Math.max(1, tile.height / 2)
    }
    Accessible.role: Accessible.Button
    Accessible.name: fullLabel
    Accessible.checkable: checkable
    Accessible.checked: checkable && active
    Accessible.onPressAction: tile.activate()
    radius: Theme.materialMotion && motion ? shapeFeedback.value + (Math.min(8, height / 4) - shapeFeedback.value) * feedback.value : restingRadius
    color: fillMotion.value
    CCMotionColor {
        id: fillMotion
        targetValue: Theme.tileFill(tile.active, mouse.containsMouse)
        animate: tile.motion && !Theme.glassEnabled
        duration: Theme.motionFeedback
    }
    border.width: Theme.materialActive ? 0 : 1
    border.color: active ? Theme.accent : Theme.chipFillHover
    opacity: enabled ? 1 : Theme.disabledOpacity
    MaterialPress { surface: tile; input: mouse; keyboardPress: keyPress.running; ink: tile.ink }

    Row {
        id: labels
        anchors.centerIn: parent
        scale: tile.contentScale
        spacing: 5
        Text {
            id: glyph
            anchors.verticalCenter: parent.verticalCenter
            text: tile.icon
            color: tile.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round(16 * FontConfig.scale)
        }
        Text {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            visible: implicitWidth + glyph.implicitWidth + labels.spacing + 12 <= tile.width
            text: tile.text
            color: tile.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round(11 * FontConfig.scale)
        }
    }

    ToolTip.visible: mouse.containsMouse && tile.enabled
    ToolTip.delay: 600
    ToolTip.text: fullLabel + (checkable ? (active ? I18n.t(": включено", ": on") : I18n.t(": выключено", ": off")) : "")

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
