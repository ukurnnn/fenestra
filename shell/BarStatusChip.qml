pragma ComponentBehavior: Bound
import QtQuick

// A quiet, readable keycap for the standard bar status indicators. The label
// reserves its widest ordinary value so a changing percentage does not move
// the adjacent modules. All input is owned by the original module.
Item {
    id: root
    property string icon: ""
    property string text: ""
    property string reserveText: ""
    property color tone: Theme.accent
    property bool hovered: false
    property bool pressed: false
    property real maximumLabelWidth: Math.round(150 * FontConfig.scale)
    readonly property real uiScale: FontConfig.scale
    readonly property real capHeight: Math.round(22 * uiScale)
    readonly property real padding: Math.round(5 * uiScale)
    readonly property color labelInk: Theme.readableInk(Theme.fg, surface.color)
    implicitWidth: badge.width + (text === "" ? 0 : padding + label.width + padding)
    implicitHeight: capHeight
    scale: pressed && Theme.motionEnabled ? 1 - 0.04 * Theme.motionIntensity : 1
    Behavior on scale { enabled: Theme.motionEnabled; NumberAnimation { duration: Theme.motionFeedback } }

    Rectangle {
        id: surface
        objectName: "statusChipSurface"
        anchors.fill: parent
        radius: Theme.materialActive ? height / 2 : Math.round(height * 0.32)
        color: {
            const base = root.hovered ? Theme.surface1 : Theme.surface
            return Qt.rgba(base.r, base.g, base.b, 1)
        }
        border.width: 1
        border.color: Theme.glassEdge
        Behavior on color { enabled: Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }
    }
    Rectangle {
        id: badge
        objectName: "statusChipBadge"
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.capHeight
        height: root.capHeight
        radius: surface.radius
        color: root.tone
        Behavior on color { enabled: Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }
        Text {
            objectName: "statusChipIcon"
            anchors.centerIn: parent
            text: root.icon
            color: Theme.readableInk(Theme.accentInk, badge.color)
            font.family: FontConfig.family
            font.pixelSize: Math.round(14 * root.uiScale)
        }
    }
    TextMetrics { id: reserved; text: root.reserveText; font: label.font }
    Text {
        id: label
        objectName: "statusChipLabel"
        anchors.left: badge.right
        anchors.leftMargin: root.padding
        anchors.verticalCenter: parent.verticalCenter
        visible: root.text !== ""
        width: Math.min(root.maximumLabelWidth, Math.max(implicitWidth, root.reserveText ? Math.ceil(reserved.advanceWidth) + 2 : 0))
        text: root.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        horizontalAlignment: root.reserveText ? Text.AlignHCenter : Text.AlignLeft
        color: root.labelInk
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * root.uiScale)
        font.weight: Font.DemiBold
    }
}
