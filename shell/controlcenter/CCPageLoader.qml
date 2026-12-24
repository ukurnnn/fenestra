pragma ComponentBehavior: Bound
import QtQuick
import ".."

Loader {
    id: page
    required property var controller
    required property string pageId
    required property url pageUrl
    readonly property bool current: controller.currentPage === pageId
    anchors.fill: parent

    // Supply cc before evaluating page bindings, including after cache eviction.
    property bool initialized: false
    Component.onCompleted: {
        reveal = current ? 1 : 0
        initialized = true
    }
    readonly property bool requested: initialized && controller.loadedPages[pageId] === true
    onRequestedChanged: {
        if (requested) setSource(pageUrl, { cc: controller })
        else source = ""
    }

    // One monotonic value drives all geometry. Reversing never jumps to a new
    // transform or forces a half-visible page to wait through an entrance delay.
    property real reveal: 0
    readonly property bool canAnimate: initialized && Theme.motionEnabled && controller.visible && !!parent && parent.visible
    readonly property int enterDuration: Theme.materialMotion ? Theme.materialSpatial - Theme.materialFade
        : Theme.glassEnabled ? Theme.motionEnter : Theme.motionFeedback
    readonly property int exitDuration: Theme.materialMotion ? Theme.materialFade : Theme.motionExit
    readonly property int holdDuration: Theme.materialMotion ? Theme.materialFade : 0
    function retarget(skipHold = false) {
        if (!initialized) return
        transit.stop()
        const target = current ? 1 : 0
        if (!canAnimate || reveal === target) {
            reveal = target
            return
        }
        hold.duration = !skipHold && current && reveal === 0 ? holdDuration : 0
        move.from = reveal
        move.to = target
        move.duration = Math.max(1, Math.round(Math.abs(target - reveal) * (current ? enterDuration : exitDuration)))
        transit.start()
    }
    onCurrentChanged: retarget()
    onCanAnimateChanged: if (!canAnimate) retarget()
    onEnterDurationChanged: if (transit.running) retarget(true)
    onExitDurationChanged: if (transit.running) retarget(true)
    onHoldDurationChanged: if (transit.running) retarget(true)

    SequentialAnimation {
        id: transit
        PauseAnimation { id: hold }
        NumberAnimation {
            id: move
            target: page
            property: "reveal"
            // An outgoing glass/classic label clears quickly under its replacement.
            easing.type: page.current ? Easing.OutCubic : Theme.materialMotion ? Easing.Linear : Easing.OutQuad
        }
    }

    // Only the incoming page receives input. When the center is hidden, its
    // retained page cannot keep descendant hover/press effects painted.
    enabled: current
    visible: controller.visible && reveal > 0
    z: current ? 1 : 0
    opacity: reveal
    transformOrigin: Item.Top
    // Material grows into place, Glass glides over its backdrop; Classic
    // changes ink without moving text. No shader, live layer or animation loop.
    scale: Theme.materialMotion ? 1 - 0.035 * Theme.motionIntensity * (1 - reveal) : 1
    transform: Translate { y: Theme.glassEnabled && Theme.motionEnabled ? 6 * Theme.motionIntensity * (1 - page.reveal) : 0 }
}
