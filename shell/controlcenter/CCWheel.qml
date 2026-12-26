pragma ComponentBehavior: Bound
import QtQuick

// A touchpad scroll belongs to the enclosing Flickable. High-resolution
// mouse wheels can deliver a single notch in several small deltas.
MouseArea {
    id: wheelArea
    required property real current
    required property real minimum
    required property real maximum
    required property real step
    property int remainder: 0
    signal adjusted(real nextValue)
    anchors.fill: parent
    acceptedButtons: Qt.NoButton
    scrollGestureEnabled: false
    onWheel: wheel => {
        const delta = wheel.angleDelta.y
        if (!delta || (delta < 0 && current <= minimum) || (delta > 0 && current >= maximum)) {
            remainder = 0
            wheel.accepted = false
            return
        }
        wheel.accepted = true
        remainder = (remainder * delta < 0 ? 0 : remainder) + delta
        const steps = Math.trunc(remainder / 120)
        remainder -= steps * 120
        expiry.restart()
        if (steps) adjusted(Math.max(minimum, Math.min(maximum, current + steps * step)))
    }
    Timer { id: expiry; interval: 400; onTriggered: wheelArea.remainder = 0 }
}
