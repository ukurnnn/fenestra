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
    padding: 12
    implicitHeight: Math.max(42, label.implicitHeight + 16)
    background: Rectangle {
        radius: Theme.tileRadius
        color: control.hovered ? Theme.chipFillHover : Theme.chipFill
        border.width: control.keyboardFocused ? 2 : 1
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
        width: 40
        height: 22
        radius: 11
        color: control.checked ? Theme.accent : Theme.surface1
        border.color: control.checked ? Theme.accent : Theme.overlay
        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
        Rectangle {
            width: 16
            height: 16
            radius: 8
            y: 3
            x: 3 + control.visualPosition * (parent.width - width - 6)
            color: control.checked ? Theme.bg : Theme.fgMuted
            Behavior on x {
                enabled: !control.down && Theme.motionEnabled
                NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic }
            }
        }
    }
}
