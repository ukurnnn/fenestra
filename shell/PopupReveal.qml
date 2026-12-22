import QtQuick

// One value for paint and travel. Never tween the layout or leave a stale
// animation running when reduced motion is enabled halfway through a frame.
NumberAnimation {
    id: motion
    required property bool shown
    property bool animateExit: false
    property int enterDuration: Theme.motionEnter
    property int exitDuration: Theme.motionExit
    property real progress: 0
    property bool ready: false
    readonly property bool allowed: Theme.motionEnabled
    target: motion
    property: "progress"
    easing.type: shown && Theme.materialMotion ? Easing.OutExpo : Easing.OutCubic

    function retarget() {
        if (!ready) return
        stop()
        const goal = shown ? 1 : 0
        const ms = shown ? enterDuration : exitDuration
        if (!allowed || (!shown && !animateExit) || progress === goal || ms <= 0) {
            progress = goal
            return
        }
        from = progress
        to = goal
        duration = Math.max(1, Math.round(ms * Math.abs(goal - progress)))
        start()
    }
    onShownChanged: retarget()
    onAllowedChanged: if (!allowed) retarget()
    Component.onCompleted: {
        progress = shown ? 1 : 0
        ready = true
    }
}
