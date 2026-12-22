pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import ".."

Switch {
    id: control
    property bool keyboardFocused: false
    // Arrow keys and activation belong to the Control Center's focus model.
    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    opacity: enabled ? 1 : Theme.disabledOpacity
    padding: Theme.controlInset
    implicitHeight: Math.max(42, label.implicitHeight + 16)
    background: Rectangle {
        radius: Theme.tileRadius
        color: control.hovered ? Theme.chipFillHover : Theme.chipFill
        border.width: control.keyboardFocused ? Theme.focusWidth : 1
        border.color: control.keyboardFocused ? Theme.accent : Theme.glassBorder
        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
    }
    contentItem: Text {
        id: label
        text: control.text
        rightPadding: control.indicator.width + 12
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        color: Theme.controlCenterRefraction ? "white" : Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
    }
    indicator: Rectangle {
        x: control.width - control.rightPadding - width
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round((Theme.materialActive ? 46 : 40) * FontConfig.scale)
        height: Math.round((Theme.materialActive ? 26 : 22) * FontConfig.scale)
        radius: Theme.glassEnabled || Theme.materialActive ? height / 2 : 5
        color: control.checked ? Theme.accent : Theme.surface1
        border.color: control.checked ? Theme.accent : Theme.overlay
        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
        Rectangle {
            width: height + (Theme.materialMotion && control.down ? 4 : 0)
            Behavior on width {
                enabled: Theme.materialMotion && control.visible
                NumberAnimation { duration: Theme.materialFade; easing.type: Easing.OutCubic }
            }
            height: parent.height - (Theme.materialActive && !control.checked && !control.down ? 12 : 6)
            radius: Theme.glassEnabled || Theme.materialActive ? height / 2 : 3
            anchors.verticalCenter: parent.verticalCenter
            Behavior on height {
                enabled: control.visible && Theme.motionEnabled
                NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic }
            }
            // Animate the normalized position so thumb resizing never retargets travel.
            property real travel: control.visualPosition
            Behavior on travel {
                enabled: Theme.materialMotion && control.visible && !control.down
                NumberAnimation {
                    duration: Theme.materialFast
                    easing.type: Easing.OutBack
                    easing.overshoot: 0.95
                }
            }
            x: 3 + (Theme.materialMotion ? travel : control.visualPosition) * (parent.width - width - 6)
            color: Theme.readableInk(control.checked ? Theme.bg : Theme.fgMuted, parent.color)
            Behavior on x {
                enabled: !Theme.materialActive && !control.down && Theme.motionEnabled
                NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic }
            }
        }
    }
}
