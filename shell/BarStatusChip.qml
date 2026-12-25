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
    // Manual Clear changes the surrounding lens, not this small label.
    // Use the outer film's actual pigment, and add only the remaining
    // same-pigment coverage.
    readonly property color outerReadingFace: Theme.glassChromeBacking(Theme.barSurfaceTint(Theme.glassIsland), false)
    readonly property real manualReadingCoverage: Theme.glassManual
        ? Theme.glassMinimumCoverage(outerReadingFace, Theme.fg, Theme.fg, Theme.glassBarContrastCoverage) : 0
    readonly property real manualReadingAlpha: !Theme.glassManual || outerReadingFace.a >= 1 ? 0
        : Math.max(0, Math.min(1, (manualReadingCoverage - outerReadingFace.a) / (1 - outerReadingFace.a)))
    readonly property color labelInk: Theme.glassManual
        ? Theme.glassSafeInk(Theme.fg, outerReadingFace, manualReadingCoverage)
        : Theme.glassEnabled ? Theme.barStatusInk(Theme.fg) : Theme.readableInk(Theme.fg, surface.color)
    implicitWidth: badge.width + (text === "" ? 0 : padding + label.width + padding)
    implicitHeight: capHeight
    scale: pressed && Theme.motionEnabled ? 1 - 0.04 * Theme.motionIntensity : 1
    Behavior on scale { enabled: Theme.motionEnabled; NumberAnimation { duration: Theme.motionFeedback } }

    Rectangle {
        id: surface
        objectName: "statusChipSurface"
        anchors.fill: parent
        radius: Theme.materialActive || Theme.glassEnabled ? height / 2 : Math.round(height * 0.32)
        color: {
            // The surrounding status island provides the glass and contrast
            // backing; these are inset pigment, never another glass lens.
            // Reinforce the bar pigment instead of injecting opposing white.
            if (Theme.glassEnabled) {
                const interactionAlpha = root.pressed ? 0.48 : root.hovered ? 0.34 : 0.18
                if (Theme.glassManual && root.text !== "")
                    return Theme.glassTint(root.outerReadingFace,
                        Math.min(1, Math.max(interactionAlpha, root.manualReadingAlpha
                            + (root.pressed ? 0.06 : root.hovered ? 0.035 : 0))))
                return Theme.glassTint(Theme.bg, interactionAlpha)
            }
            const base = root.hovered ? Theme.surface1 : Theme.surface
            return Qt.rgba(base.r, base.g, base.b, 1)
        }
        border.width: 1
        border.color: Theme.glassEnabled ? Theme.glassTint(Theme.fg, root.hovered ? 0.20 : 0.11) : Theme.glassEdge
        // Do not fade the old Auto fill out over the newly clear lens.
        Behavior on color { enabled: Theme.motionEnabled && !Theme.glassManual; ColorAnimation { duration: Theme.motionFeedback } }
    }
    Rectangle {
        id: badge
        objectName: "statusChipBadge"
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.capHeight
        height: root.capHeight
        radius: surface.radius
        color: Theme.glassEnabled
            ? Qt.tint(Theme.bg, Theme.glassTint(root.tone, root.pressed ? 0.42 : root.hovered ? 0.32 : 0.22))
            : root.tone
        Behavior on color { enabled: Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }
        Text {
            objectName: "statusChipIcon"
            anchors.centerIn: parent
            text: root.icon
            color: Theme.readableInk(Theme.glassEnabled ? root.tone : Theme.accentInk, badge.color)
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
