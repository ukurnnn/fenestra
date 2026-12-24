pragma ComponentBehavior: Bound
import QtQuick
import ".."

// A newly selected face gets a short one-shot fade. The old clock/metric
// component is unloaded normally; no duplicate sampling or idle animation.
Loader {
    id: root
    property bool transitionEnabled: false
    onLoaded: {
        fade.stop()
        opacity = transitionEnabled ? 0 : 1
        if (transitionEnabled) fade.start()
    }
    onTransitionEnabledChanged: if (!transitionEnabled) { fade.stop(); opacity = 1 }
    onActiveChanged: if (!active) { fade.stop(); opacity = 1 }
    NumberAnimation {
        id: fade
        target: root
        property: "opacity"
        to: 1
        duration: Theme.materialFast
        easing.type: Easing.OutCubic
    }
}
