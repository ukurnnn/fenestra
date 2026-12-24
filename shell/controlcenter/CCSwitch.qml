pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import ".."

Switch {
    id: control
    property bool keyboardFocused: false
    readonly property bool motion: visible && enabled && Theme.motionEnabled && (!Window.window || Window.window.visible)
    // Arrow keys and activation belong to the Control Center's focus model.
    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    opacity: enabled ? 1 : Theme.disabledOpacity
    padding: Theme.controlInset
    verticalPadding: 8
    implicitHeight: Math.max(42, Math.max(implicitContentHeight, implicitIndicatorHeight) + topPadding + bottomPadding)
    background: Rectangle {
        id: surface
        radius: Theme.tileRadius
        color: surfaceColor.value
        CCMotionColor {
            id: surfaceColor
            targetValue: Theme.glassEnabled ? Theme.tileFill(false, control.hovered)
                : control.hovered ? Theme.chipFillHover : Theme.chipFill
            animate: control.motion && !Theme.glassEnabled
            duration: Theme.motionFeedback
        }
        border.width: control.keyboardFocused ? Theme.focusWidth : 1
        border.color: control.keyboardFocused ? Theme.controlFocusInk(surface.color, label.color) : Theme.glassBorder
    }
    contentItem: Item {
        // Only the wrapper is stretched by Switch. Leaving Text at its natural
        // height avoids a width/height binding loop as long labels reflow.
        implicitWidth: label.implicitWidth
        implicitHeight: label.implicitHeight
        Text {
            id: label
            width: parent.width
            anchors.verticalCenter: parent.verticalCenter
            text: control.text
            leftPadding: control.mirrored ? control.indicator.width + Theme.controlInset : 0
            rightPadding: control.mirrored ? 0 : control.indicator.width + Theme.controlInset
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            color: Theme.tileInk(false, false, false, surface.color)
            font.family: FontConfig.family
            font.pixelSize: Math.round(12 * FontConfig.scale)
        }
    }
    indicator: Rectangle {
        x: control.mirrored ? control.leftPadding : control.width - control.rightPadding - width
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round((Theme.materialActive ? 46 : 40) * FontConfig.scale)
        implicitHeight: Math.round((Theme.materialActive ? 26 : 22) * FontConfig.scale)
        radius: Theme.glassEnabled || Theme.materialActive ? height / 2 : 5
        color: trackColor.value
        border.color: control.checked ? Theme.accent : Theme.overlay
        CCMotionColor {
            id: trackColor
            targetValue: control.checked ? Theme.accent : Theme.surface1
            animate: control.motion
            duration: Theme.motionFeedback
        }
        Rectangle {
            // The thumb yields under pressure; the track and touch target do not.
            CCMotionValue {
                id: squeeze
                targetValue: control.down && control.motion
                    ? (Theme.materialActive ? 4 : Theme.glassEnabled ? 2 : 0) * Theme.motionIntensity : 0
                animate: control.motion
                duration: Theme.materialMotion ? Theme.materialFade : Math.round(Theme.motionFeedback / 2)
                range: 4
            }
            CCMotionValue {
                id: thumbSize
                targetValue: control.indicator.height - (Theme.materialActive && !control.checked && !control.down ? 12 : 6)
                animate: control.motion
                duration: Theme.motionFeedback
                range: 6
            }
            width: height + squeeze.value
            height: thumbSize.value
            radius: Theme.glassEnabled || Theme.materialActive ? height / 2 : 3
            anchors.verticalCenter: parent.verticalCenter
            // Drag directly with the pointer. The visual thumb retargets from
            // its current position after release, and reduced motion snaps.
            CCMotionValue {
                id: travel
                targetValue: control.visualPosition
                animate: control.motion && !control.down
                duration: Theme.materialMotion ? Theme.materialFast : Theme.glassEnabled ? Theme.motionEnter : Theme.motionFeedback
                easingType: Theme.materialMotion ? Easing.OutBack : Easing.OutCubic
                overshoot: Theme.motionOvershoot
            }
            x: 3 + Math.max(0, Math.min(1, travel.value)) * Math.max(0, parent.width - width - 6)
            color: Theme.readableInk(control.checked ? Theme.bg : Theme.fgMuted, parent.color)
        }
    }
}
