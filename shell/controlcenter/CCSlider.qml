pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import ".."

// The surrounding CCGridNavigation owns arrow/Enter. A pointer drag must
// not strand Escape in a Qt Quick Controls focus scope.
Slider {
    id: slider
    focusPolicy: Qt.NoFocus
    signal stepped(real nextValue)
    CCWheel {
        current: slider.value
        minimum: slider.from
        maximum: slider.to
        step: slider.stepSize
        onAdjusted: nextValue => slider.stepped(nextValue)
    }
    hoverEnabled: true
    implicitHeight: Math.max(36, Math.round(30 * FontConfig.scale))
    padding: 6
    background: Rectangle {
        x: slider.leftPadding
        y: slider.topPadding + (slider.availableHeight - height) / 2
        width: slider.availableWidth
        height: Math.round((Theme.materialActive ? 12 : CCDesign.compact ? 5 : 8) * FontConfig.scale)
        radius: height / 2
        color: Theme.chipFillHover
        Rectangle {
            width: parent.width * slider.visualPosition
            height: parent.height
            radius: parent.radius
            color: Theme.accent
        }
    }
    handle: Rectangle {
        implicitWidth: Math.round((Theme.materialActive ? 7 : 18) * FontConfig.scale)
        implicitHeight: Math.round((Theme.materialActive ? 24 : 18) * FontConfig.scale)
        x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
        y: slider.topPadding + (slider.availableHeight - height) / 2
        radius: CCDesign.compact ? 4 : width / 2
        color: Theme.readableInk(Theme.fg, Theme.accent)
        border.color: Theme.accent
        border.width: 2
        scale: !Theme.motionEnabled ? 1 : slider.pressed ? 0.94 : slider.hovered ? 1.08 : 1
        Behavior on scale { NumberAnimation { duration: CCDesign.feedback } }
    }
}
