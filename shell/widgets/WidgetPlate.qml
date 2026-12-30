pragma ComponentBehavior: Bound
import QtQuick
import ".."

// Desktop cards share one material. Keep the actual input/blur bounds in the
// panel: the plate is only paint and never runs a second capture or animation.
Rectangle {
    id: root
    property bool furnished: true
    property bool editing: WidgetConfig.editMode
    property real uiScale: 1
    readonly property bool paleGlass: Theme.luminance(Theme.bg) >= 0.18
    readonly property color glassTone: Qt.tint(Theme.bg, paleGlass ? "#48ffffff" : "#50000000")
    // Bound the glass luminance even without a compositor blur implementation.
    // Avoid the old nearly opaque fill at normal density.
    readonly property real glassAlpha: {
        const requested = 0.28 + 0.58 * Theme.glassDensity
        const backdrop = paleGlass ? "#000000" : "#ffffff"
        const tone = glassTone
        // At least WCAG AA with a selected black or white foreground.
        // Increase density only when the worst backdrop needs protection.
        for (let a = requested; a < 1; a += 0.01) {
            const luma = Theme.luminance(Qt.tint(backdrop, Theme.glassTint(tone, a)))
            if (paleGlass ? luma >= 0.20 : luma <= 0.17) return a
        }
        return 1
    }
    // The shared material uses this bounded pigment. Measure the actual
    // centre film in contrast tests, not an imaginary sampled background.
    readonly property color glassTop: lens.glassFace
    readonly property color glassBottom: lens.glassFace
    // Material cards are elevated one tonal step from the shell canvas.
    // The muted outline also keeps their silhouette on a matching wallpaper.
    readonly property color solidTone: Theme.materialActive
        ? Qt.tint(Theme.solidSurface, Theme.glassTint(Theme.solidSurface1, 0.60)) : Theme.bg
    readonly property color plateRim: Theme.glassTint(paleGlass ? "#000000" : "#ffffff",
        (paleGlass ? 0.24 : 0.32) * Math.min(1.5, Theme.glassBorderStrength))
    readonly property color plateGlint: Theme.glassTint("#ffffff",
        (paleGlass ? 0.26 : 0.12) * Math.min(1.5, Theme.glassHighlightStrength))
    readonly property color inkReference: Theme.glassEnabled
        ? Qt.tint(paleGlass ? "black" : "white", paleGlass ? glassBottom : glassTop)
        : solidTone

    // Keep an accent recognizable instead of instantly replacing both CPU
    // and memory with the same monochrome ink on a demanding backdrop.
    function readableAccent(preferred) {
        if (!Theme.glassEnabled && !Theme.materialActive) return preferred
        const base = Theme.luminance(inkReference)
        const pole = base > 0.179 ? 0 : 1
        for (let amount = 0; amount < 1; amount += 0.05) {
            const mixed = Qt.tint(preferred, Qt.rgba(pole, pole, pole, amount))
            const luma = Theme.luminance(mixed)
            if ((Math.max(luma,base)+0.05)/(Math.min(luma,base)+0.05) >= 4.65)
                return mixed
        }
        return Qt.rgba(pole,pole,pole,1)
    }

    color: furnished && !Theme.glassEnabled ? solidTone : "transparent"
    radius: Math.min(width / 2, height / 2,
        (Theme.materialActive ? 24 : Theme.glassEnabled ? 20 : 12) * uiScale)
    border.width: !furnished ? 0 : root.editing ? 2 : Theme.glassEnabled ? 0 : 1
    border.color: root.editing ? Theme.accent : Theme.materialActive
        ? Theme.glassTint(Theme.readableInk(Theme.fg, solidTone), 0.15) : Theme.surface1

    // One shared optical material for clock and stats plates. Contrast
    // stays local to the reading face, while the border is allowed to catch
    // light. The host owns the compositor blur region and hitbox.
    GlassSurface {
        id: lens
        anchors.fill: parent
        z: -1
        visible: root.furnished && Theme.glassEnabled
        radius: root.radius
        materialKind: "panel"
        readingSurface: true
        customReadingTint: true
        base: Theme.glassTint(root.glassTone, root.glassAlpha)
        edge: root.plateRim
        innerGlow: root.plateGlint
        highlight: true
        borderWidth: 1
        animateColor: false
    }
}
