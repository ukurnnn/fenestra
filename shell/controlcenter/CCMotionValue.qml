pragma ComponentBehavior: Bound
import QtQuick

// A finite animation for painted geometry. Reversals start from the current
// value; disabling/reducing motion cancels the animation and snaps immediately.
QtObject {
    id: motion
    required property real targetValue
    required property bool animate
    required property int duration
    property int easingType: Easing.OutCubic
    property real overshoot: 0
    property real range: 1
    property real value: 0
    readonly property bool running: transition.running
    property bool initialized: false

    function retarget() {
        if (!initialized) return
        transition.stop()
        const distance = Math.abs(targetValue - value)
        if (!animate || duration <= 0 || distance < 0.0001) {
            value = targetValue
            return
        }
        transition.from = value
        transition.to = targetValue
        transition.duration = Math.max(1, Math.round(duration * Math.min(1, distance / Math.max(0.0001, range))))
        transition.easing.type = easingType
        transition.easing.overshoot = overshoot
        transition.start()
    }
    function retime() { if (running) retarget() }

    Component.onCompleted: {
        value = targetValue
        initialized = true
    }
    onTargetValueChanged: retarget()
    onAnimateChanged: retarget()
    onDurationChanged: retime()
    onEasingTypeChanged: retime()
    onOvershootChanged: retime()

    readonly property NumberAnimation transition: NumberAnimation {
        target: motion
        property: "value"
    }
}
