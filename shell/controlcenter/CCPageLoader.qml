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
    function retarget() {
        if (!initialized) return
        transit.stop()
        const target = current ? 1 : 0
        if (!canAnimate || reveal === target) {
            reveal = target
            return
        }
        hold.duration = Theme.materialMotion && current && reveal === 0 ? Theme.materialFade : 0
        const enter = Theme.materialMotion ? Theme.materialSpatial - Theme.materialFade
            : Theme.glassEnabled ? Theme.motionEnter : Theme.motionFeedback
        const exit = Theme.materialMotion ? Theme.materialFade : Theme.motionExit
        move.from = reveal
        move.to = target
        move.duration = Math.max(1, Math.round(Math.abs(target - reveal) * (current ? enter : exit)))
        transit.start()
    }
    onCurrentChanged: retarget()
    onCanAnimateChanged: if (!canAnimate) retarget()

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
    scale: Theme.materialMotion ? 0.965 + 0.035 * reveal : 1
    transform: Translate { y: Theme.glassEnabled && Theme.motionEnabled ? 6 * (1 - page.reveal) : 0 }
}
