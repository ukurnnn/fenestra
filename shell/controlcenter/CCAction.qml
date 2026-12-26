pragma ComponentBehavior: Bound
import QtQuick
import ".."

// Preserve CCTile's pointer, activation and focus model. The same action
// should not acquire a second MouseArea when given a different visual role.
CCTile {
    id: action
    enum Kind { Primary, Secondary, Link, Destructive, Choice, Preview, Toggle }
    property int kind: CCAction.Secondary
    readonly property bool prominent: enabled && kind === CCAction.Primary
    readonly property bool quiet: !active && (kind === CCAction.Link || kind === CCAction.Choice)
    readonly property color neutral: Theme.tileFill(false, false)
    readonly property color baseFill: prominent ? Theme.accent
        : quiet && !hovered && !Theme.glassEnabled ? Qt.rgba(neutral.r, neutral.g, neutral.b, 0)
        : Theme.tileFill(active, hovered)
    readonly property color backgroundInk: kind === CCAction.Destructive ? Theme.red
        : kind === CCAction.Link ? Theme.accent : Theme.fg
    Accessible.checkable: kind === CCAction.Toggle || kind === CCAction.Choice || kind === CCAction.Preview
    Accessible.checked: Accessible.checkable && active
    radius: Theme.materialActive && (prominent || kind === CCAction.Toggle)
        ? height * 0.5 - pressedBlend * (height * 0.5 - 8)
        : kind === CCAction.Choice ? Math.min(height / 3, CCDesign.rowRadius) : CCDesign.rowRadius
    border.width: keyboardFocused ? Theme.focusWidth + 1
        : kind === CCAction.Destructive || (kind === CCAction.Preview && active) ? 2
        : !quiet && !Theme.materialActive ? 1 : 0
    border.color: keyboardFocused ? (quiet && !hovered ? ink : Theme.controlFocusInk(color, ink))
        : kind === CCAction.Destructive ? Theme.red : active ? Theme.accent : CCDesign.rule
    targetFill: baseFill
    ink: prominent ? Theme.readableInk(Theme.bg, color)
        : active || Theme.glassEnabled ? Theme.tileInk(active, hovered, false, color)
        : Theme.readableInk(backgroundInk, color.a < 0.5 ? Theme.bg : color)
    detailInk: prominent || (quiet && !hovered) ? ink : Theme.tileInk(active, hovered, true, color)
}
