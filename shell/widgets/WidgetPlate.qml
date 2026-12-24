pragma ComponentBehavior: Bound
import QtQuick
import ".."

// Desktop cards share one material. Keep the actual input/blur bounds in the
// panel: the plate is only paint and never runs a second capture or animation.
Rectangle {
    id: root
    property bool furnished: true
    property real uiScale: 1
    readonly property bool paleGlass: Theme.luminance(Theme.bg) >= 0.18
    readonly property color glassTone: Qt.tint(Theme.bg, paleGlass ? "#48ffffff" : "#50000000")
    readonly property color topTone: Qt.tint(glassTone, paleGlass ? "#20ffffff" : "#0affffff")
    readonly property color bottomTone: Qt.tint(glassTone, paleGlass ? "#08000000" : "#10000000")
    // Bound the glass luminance even without a compositor blur implementation.
    // Avoid the old nearly opaque fill at normal density.
    readonly property real glassAlpha: {
        const requested = 0.60 + 0.24 * Theme.glassDensity
        const backdrop = paleGlass ? "#000000" : "#ffffff"
        const tone = paleGlass ? bottomTone : topTone
        // At least WCAG AA with a selected black or white foreground.
        // Increase density only when the worst backdrop needs protection.
        for (let a = requested; a < 1; a += 0.02) {
            const luma = Theme.luminance(Qt.tint(backdrop, Theme.glassTint(tone, a)))
            if (paleGlass ? luma >= 0.20 : luma <= 0.17) return a
        }
        return 1
    }
    readonly property color glassTop: Theme.glassTint(topTone, glassAlpha)
    readonly property color glassBottom: Theme.glassTint(bottomTone, glassAlpha)
    readonly property color solidTone: Theme.materialActive ? Theme.solidSurface : Theme.bg
    readonly property color inkReference: Theme.glassEnabled
        ? Qt.tint(paleGlass ? "black" : "white", paleGlass ? glassBottom : glassTop)
        : solidTone

    // Keep an accent recognizable instead of instantly replacing both CPU
    // and memory with the same monochrome ink on a demanding backdrop.
    function readableAccent(preferred) {
        const fallback = Theme.readableInk(preferred, inkReference)
        if (!Theme.glassEnabled && !Theme.materialActive) return preferred
        const base = Theme.luminance(inkReference)
        for (let amount = 0; amount < 1; amount += 0.05) {
            const mixed = Qt.tint(preferred, Theme.glassTint(fallback, amount))
            const luma = Theme.luminance(mixed)
            if ((Math.max(luma,base)+0.05)/(Math.min(luma,base)+0.05) >= 4.55)
                return mixed
        }
        return fallback
    }

    color: furnished && !Theme.glassEnabled ? solidTone : "transparent"
    radius: Math.min(width / 2, height / 2,
        (Theme.materialActive ? 24 : Theme.glassEnabled ? 20 : 12) * uiScale)
    border.width: !furnished ? 0 : WidgetConfig.editMode ? 2 : Theme.materialActive || Theme.glassEnabled ? 0 : 1
    border.color: WidgetConfig.editMode ? Theme.accent : Theme.surface1

    // A real translucent plate with a directional rim; blur is provided
    // separately by the compositor, rather than a wallpaper approximation.
    Rectangle {
        anchors.fill: parent
        z: -1
        visible: root.furnished && Theme.glassEnabled
        radius: root.radius
        gradient: Gradient {
            GradientStop { position: 0; color: root.glassTop }
            GradientStop { position: 1; color: root.glassBottom }
        }
        border.width: 1
        border.color: Theme.glassTint(root.paleGlass ? "#ffffff" : Theme.fg,
            0.26 * Math.min(1.5, Theme.glassBorderStrength))
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            color: "transparent"
            radius: Math.max(0, root.radius - 1)
            border.width: 1
            border.color: Theme.glassTint(root.paleGlass ? "#282828" : "#ffffff",
                0.08 * Math.min(1.5, Theme.glassHighlightStrength))
        }
    }
}
