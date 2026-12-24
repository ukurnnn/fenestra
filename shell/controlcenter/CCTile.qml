pragma ComponentBehavior: Bound
import QtQuick
import ".."

Rectangle {
    id: tile

    readonly property color ink: Theme.tileInk(active, hovered, false, color)
    readonly property color detailInk: Theme.tileInk(active, hovered, true, color)
    property string text: ""
    property string subtext: ""
    // Opt in for descriptive cards; all existing compact tile subtitles stay single-line.
    property int subtextMaximumLineCount: 1
    property string icon: ""
    // Optional native artwork instead of a glyph; empty tiles do not instantiate it.
    property Component iconDelegate: null
    property int iconPixelSize: 18
    property bool active: false
    property bool keyboardFocused: false
    property bool hovered: tileMouse.containsMouse

    readonly property bool motion: visible && enabled && Theme.motionEnabled && (!Window.window || Window.window.visible)
    readonly property int pressTime: Theme.materialMotion ? Theme.materialFade : Math.round(Theme.motionFeedback / 2)
    readonly property bool down: enabled && (tileMouse.containsPress || keyPress.running)
    readonly property bool engaged: enabled && (hovered || keyboardFocused)

    signal clicked()

    // The focus model calls activate(); pointer clicks already have a physical
    // press. The action is synchronous in both cases, even with motion disabled.
    function activate() {
        if (!enabled) return
        if (motion) keyPress.restart()
        clicked()
    }
    Timer { id: keyPress; interval: tile.pressTime }
    onMotionChanged: if (!motion) keyPress.stop()

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.description: subtext
    Accessible.onPressAction: tile.activate()
    opacity: enabled ? 1 : Theme.disabledOpacity

    // Move the ink, not the hit target: a press on the last pixel is still a
    // click on release. The focus ring likewise stays full-size and immediate.
    property real pressure: down ? 1 : 0
    Behavior on pressure {
        enabled: tile.motion
        NumberAnimation {
            duration: tile.down ? tile.pressTime : Theme.materialMotion ? Theme.materialFast : Theme.motionFeedback
            easing.type: !tile.down && Theme.materialMotion ? Easing.OutBack : Easing.OutCubic
            easing.overshoot: 0.7
        }
    }
    readonly property real restingRadius: Theme.materialActive && active ? height / 2 : Theme.tileRadius
    property real shapeRadius: restingRadius
    Behavior on shapeRadius {
        enabled: tile.motion && Theme.materialActive
        NumberAnimation { duration: Theme.materialFast; easing.type: Easing.OutCubic }
    }
    radius: Theme.materialMotion && motion
        ? shapeRadius + (Math.min(10, height / 4) - shapeRadius) * pressure : restingRadius
    color: Theme.tileFill(tile.active, tile.hovered)
    border.color: tile.keyboardFocused ? Theme.controlFocusInk(tile.color, tile.ink) : (tile.active ? Theme.accent : Theme.chipFillHover)
    border.width: tile.keyboardFocused ? Theme.focusWidth : (Theme.materialActive ? 0 : 1)

    Behavior on color { enabled: tile.motion && !Theme.glassEnabled; ColorAnimation { duration: Theme.motionFeedback } }
    Behavior on border.color { enabled: tile.motion && !tile.keyboardFocused; ColorAnimation { duration: Theme.motionFeedback } }

    Rectangle {
        anchors.fill: parent
        radius: tile.radius
        visible: !Theme.glassEnabled
        color: tile.ink
        opacity: tile.down ? (Theme.materialMotion ? 0.05 : 0.12)
            : Theme.materialActive && tile.engaged && tile.active ? 0.08 : 0
        Behavior on opacity { enabled: tile.motion; NumberAnimation { duration: Theme.motionFeedback } }
    }

    // A small reflection on the rim, not a second translucent fill over text.
    Rectangle {
        visible: Theme.glassEnabled && tile.engaged
        anchors.horizontalCenter: parent.horizontalCenter
        y: 1
        width: Math.min(42, parent.width * 0.32)
        height: 1
        color: tile.ink
        opacity: tile.motion ? 0.36 - 0.17 * tile.pressure : 0.36
    }

    MaterialPress {
        surface: tile
        input: tileMouse
        keyboardPress: keyPress.running
        ink: tile.ink
    }

    Column {
        anchors.centerIn: parent
        width: parent.width - 16
        spacing: 4
        scale: !tile.motion ? 1 : Theme.materialActive ? 1 - (1 - Theme.tilePressScale) * tile.pressure
            : Theme.glassEnabled ? 1 - 0.016 * tile.pressure : 1
        transform: Translate { y: Theme.glassEnabled && tile.motion ? 1.5 * tile.pressure : 0 }

        Loader {
            anchors.horizontalCenter: parent.horizontalCenter
            active: tile.iconDelegate !== null
            visible: active
            sourceComponent: tile.iconDelegate
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: tile.icon
            visible: tile.iconDelegate === null && tile.icon !== ""
            color: tile.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round((tile.iconPixelSize) * FontConfig.scale)}

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: tile.text
            textFormat: Text.PlainText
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
            textFormat: Text.PlainText
            visible: tile.subtext !== ""
            wrapMode: Text.Wrap
            maximumLineCount: tile.subtextMaximumLineCount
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
