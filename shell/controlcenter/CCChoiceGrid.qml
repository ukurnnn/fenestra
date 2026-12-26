pragma ComponentBehavior: Bound
import QtQuick
import ".."

// Reuse the measured grid positions (including wrapping and capped widths).
// Only the visual marker moves. The delegates keep their keyboard indexes.
CCTileGrid {
    id: choices
    spacing: 4
    readonly property Item selectedItem: {
        for (let i = 0; i < count; ++i) {
            const item = itemAt(i)
            if (item && item.active) return item
        }
        return null
    }
    Rectangle {
        z: -1
        radius: CCDesign.rowRadius
        width: Math.min(choices.width, choices.columns * (choices.tileWidth + choices.spacing) - choices.spacing)
        height: choices.implicitHeight
        color: Theme.glassEnabled ? "transparent" : Theme.glassCard
        border.color: CCDesign.rule
    }
    Rectangle {
        visible: !!choices.selectedItem
        width: choices.selectedItem ? Math.min(56, choices.selectedItem.width * 0.45) : 0
        height: 3
        radius: 1.5
        color: Theme.accent
        x: choices.selectedItem ? choices.selectedItem.x + (choices.selectedItem.width - width) / 2 : 0
        y: choices.selectedItem ? choices.selectedItem.y + choices.selectedItem.height - height : 0
        Behavior on x {
            enabled: choices.visible && Theme.motionEnabled && choices.rows === 1
            NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic }
        }
    }
}
