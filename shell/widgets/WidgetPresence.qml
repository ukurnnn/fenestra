pragma ComponentBehavior: Bound
import QtQuick
import ".."

// Presentation only: coordinates, drag masks and saved geometry are owned
// by the panel. Keep its window mapped through exit and interrupt from the
// presented value if the user toggles it again.
QtObject {
    id: root
    required property var host
    required property bool shown
    readonly property bool animate: Theme.motionEnabled && !WidgetConfig.editMode
    property bool completed: false
    property real progress: 0
    readonly property real spatialScale: Theme.materialMotion && animate
        ? 1 - 0.045 * (Theme.motionIntensity ?? 1) * (1 - progress) : 1
    readonly property bool running: movement.running

    function sync(withMotion) {
        movement.stop()
        const target = shown ? 1 : 0
        if (shown) host.visible = true
        const duration = shown ? (Theme.materialMotion ? Theme.materialSpatial : Theme.motionEnter) : Theme.motionExit
        if (!withMotion || !animate || duration <= 0 || Math.abs(target-progress) < 0.001) {
            progress = target
            host.visible = shown
            return
        }
        movement.from = progress
        movement.to = target
        movement.duration = Math.max(1, Math.round(duration * Math.abs(target-progress)))
        movement.easing.type = shown ? Easing.OutCubic : Easing.InCubic
        movement.start()
    }
    onShownChanged: if (completed) sync(true)
    onAnimateChanged: if (completed && !animate) sync(false)
    Component.onCompleted: {
        completed = true
        sync(false)
    }
    readonly property NumberAnimation movement: NumberAnimation {
        target: root
        property: "progress"
        onFinished: if (!root.shown) root.host.visible = false
    }
}
