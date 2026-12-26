pragma ComponentBehavior: Bound
import QtQuick
import ".."

// A readable, non-interactive entry. Only actual keyboard focus adds a ring.
Rectangle {
    property bool highlighted: false
    property int rowIndex: 0
    radius: CCDesign.compact ? 0 : CCDesign.rowRadius
    color: Theme.glassEnabled ? Theme.tileFill(false, false)
        : CCDesign.compact && rowIndex % 2 === 0 ? Theme.chipFill : "transparent"
    border.width: highlighted ? Theme.focusWidth : 0
    border.color: Theme.accent
}
