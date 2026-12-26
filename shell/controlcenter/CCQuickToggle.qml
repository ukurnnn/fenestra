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
    property bool keyboardFocused: false
    property bool divided: false
    readonly property color restingFill: Theme.tileFill(false, false)
    readonly property color ink: Theme.tileInk(active, mouse.containsMouse, false, color.a < 0.5 ? restingFill : color)
    readonly property bool motion: visible && enabled && Theme.motionEnabled && (!Window.window || Window.window.visible)
    readonly property bool down: enabled && (mouse.containsPress || keyPress.running)
    readonly property real restingRadius: Theme.materialActive && active ? height / 2 : CCDesign.rowRadius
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
        targetValue: tile.active || mouse.containsMouse ? Theme.tileFill(tile.active, mouse.containsMouse)
            : Qt.rgba(tile.restingFill.r, tile.restingFill.g, tile.restingFill.b, 0)
        animate: tile.motion && !Theme.glassEnabled
        duration: Theme.motionFeedback
    }
    border.width: keyboardFocused ? Theme.focusWidth : 0
    border.color: ink
    Rectangle {
        visible: tile.divided && !tile.active && !mouse.containsMouse && !tile.keyboardFocused
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: parent.height * 0.46
        color: CCDesign.rule
    }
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
            visible: implicitWidth + glyph.implicitWidth + 2 * labels.spacing + marker.width + 12 <= tile.width
            text: tile.text
            color: tile.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round(11 * FontConfig.scale)
        }
        Item {
            id: marker
            width: tile.checkable ? 20 : 10
            height: 12
            anchors.verticalCenter: parent.verticalCenter
            Rectangle {
                visible: tile.checkable
                anchors.fill: parent
                radius: CCDesign.compact ? 3 : height / 2
                color: "transparent"
                border.color: tile.ink
                Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    color: tile.ink
                    y: 3
                    x: tile.active ? 11 : 3
                    Behavior on x {
                        enabled: tile.motion
                        NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic }
                    }
                }
            }
            Text {
                visible: !tile.checkable
                anchors.centerIn: parent
                text: "›"
                font.pixelSize: 16
                color: tile.ink
            }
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
