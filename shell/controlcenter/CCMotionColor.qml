pragma ComponentBehavior: Bound
import QtQuick

// Explicitly stop a color transition on reduce/disable. QML Behavior's
// enabled flag only specifies how *subsequent* target writes are handled.
QtObject {
    id: motion
    required property color targetValue
    required property bool animate
    required property int duration
    property color value: "transparent"
    property bool initialized: false
    readonly property bool running: transition.running

    function retarget() {
        if (!initialized) return
        transition.stop()
        if (!animate || duration <= 0 || value.toString() === targetValue.toString()) {
            value = targetValue
            return
        }
        transition.from = value
        transition.to = targetValue
        transition.duration = duration
        transition.start()
    }
    Component.onCompleted: {
        value = targetValue
        initialized = true
    }
    onTargetValueChanged: retarget()
    onAnimateChanged: retarget()
    onDurationChanged: if (running) retarget()
    readonly property ColorAnimation transition: ColorAnimation {
        target: motion
        property: "value"
        easing.type: Easing.OutCubic
    }
}
