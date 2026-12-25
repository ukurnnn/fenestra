pragma ComponentBehavior: Bound
import QtQuick

// Shared keycap for the horizontal bar and the narrow side rails.
Item {
    id: root
    property string currentLayout: CompositorService.layoutLabel
    property bool connected: CompositorService.streamConnected
    property bool compact: false
    property bool hovered: false
    property bool pressed: false
    readonly property bool available: connected && currentLayout !== "" && currentLayout !== "—"
    readonly property real uiScale: FontConfig.scale
    readonly property real capHeight: Math.round(22 * uiScale)
    readonly property real gap: Math.round(5 * uiScale)
    implicitWidth: keycap.implicitWidth + (compact ? 0 : keyboardGlyph.implicitWidth + gap)
    implicitHeight: capHeight

    Text {
        id: keyboardGlyph
        visible: !root.compact
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: "󰌌"
        color: Theme.fgMuted
        font.family: FontConfig.family
        font.pixelSize: Math.round(15 * root.uiScale)
    }

    Rectangle {
        id: keycap
        objectName: "layoutKeycap"
        implicitWidth: Math.max(Math.round(31 * root.uiScale), label.implicitWidth + Math.round(12 * root.uiScale))
        width: Math.min(implicitWidth, Math.max(0, root.width - (root.compact ? 0 : keyboardGlyph.implicitWidth + root.gap)))
        height: root.capHeight
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        radius: Theme.glassEnabled ? height / 2 : Math.round(height * 0.32)
        // A small opaque keycap stays readable over arbitrary glass backdrops.
        color: root.available ? (root.hovered ? Theme.accent2 : Theme.accent) : Theme.solidSurface
        border.width: 1
        border.color: root.available ? Theme.glassTint(Theme.accent, 0.65) : Theme.glassEdge
        scale: root.pressed && root.available && Theme.motionEnabled ? 1 - 0.06 * Theme.motionIntensity : 1
        Behavior on color { enabled: Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }
        Behavior on scale { enabled: Theme.motionEnabled; NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic } }
        Text {
            id: label
            objectName: "layoutKeycapText"
            anchors.centerIn: parent
            width: Math.min(implicitWidth, Math.max(0, keycap.width - Math.round(6 * root.uiScale)))
            text: root.available ? root.currentLayout : "—"
            textFormat: Text.PlainText
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            color: Theme.readableInk(root.available ? Theme.accentInk : Theme.fgMuted, keycap.color)
            font.family: FontConfig.family
            font.pixelSize: Math.round(12 * root.uiScale)
            font.weight: Font.DemiBold
        }
    }
}
