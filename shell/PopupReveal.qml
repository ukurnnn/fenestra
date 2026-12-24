import QtQuick

// Alpha is monotonic. Spatial motion has its own retargetable track so a
// Material spring never drives opacity or the mapped/closing lifecycle past
// its endpoints. Both animations stop immediately when motion is disabled.
NumberAnimation {
    id: motion
    required property bool shown
    property bool animateExit: false
    property int enterDuration: Theme.motionEnter
    property int exitDuration: Theme.motionExit
    property real progress: 0
    property real spatialProgress: 0
    property bool ready: false
    readonly property bool allowed: Theme.motionEnabled
    target: motion
    property: "progress"
    easing.type: shown ? (Theme.materialMotion ? Easing.OutQuint : Easing.OutCubic) : Easing.InCubic

    property NumberAnimation spatialMotion: NumberAnimation {
        target: motion
        property: "spatialProgress"
        easing.type: motion.shown && Theme.materialMotion && Theme.motionOvershoot > 0
            ? Easing.OutBack : motion.shown ? Easing.OutCubic : Easing.InCubic
        easing.overshoot: Theme.motionOvershoot
    }

    function retarget() {
        if (!ready) return
        stop()
        spatialMotion.stop()
        const goal = shown ? 1 : 0
        const ms = shown ? enterDuration : exitDuration
        if (!allowed || (!shown && !animateExit) || progress === goal || ms <= 0) {
            progress = goal
            spatialProgress = goal
            return
        }
        from = progress
        to = goal
        duration = Math.max(1, Math.round(ms * Math.abs(goal - progress)))
        spatialMotion.from = spatialProgress
        spatialMotion.to = goal
        spatialMotion.duration = duration
        spatialMotion.start()
        start()
    }
    onShownChanged: retarget()
    onAllowedChanged: if (!allowed) retarget()
    onEnterDurationChanged: if (ready && running && shown) retarget()
    onExitDurationChanged: if (ready && running && !shown) retarget()
    Component.onCompleted: {
        progress = shown ? 1 : 0
        spatialProgress = progress
        ready = true
    }
}
