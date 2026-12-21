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
    Component.onCompleted: initialized = true
    readonly property bool requested: initialized && controller.loadedPages[pageId] === true
    onRequestedChanged: {
        if (requested) setSource(pageUrl, { cc: controller })
        else source = ""
    }

    // Only the incoming page receives input, even if the outgoing page is on top.
    enabled: current
    visible: opacity > 0
    opacity: current ? 1 : 0
    Behavior on opacity {
        enabled: page.controller.visible && Theme.motionEnabled
        NumberAnimation {
            duration: page.current ? Theme.motionEnter : Theme.motionExit
            easing.type: Easing.OutCubic
        }
    }
    transform: Translate { y: Theme.motionEnabled ? 8 * (1 - page.opacity) : 0 }
}
