pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: panel
    anchors { top: true; bottom: true; left: true; right: true }
    visible: false
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: closing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    property bool closing: false
    readonly property real revealProgress: reveal.progress
    readonly property real popupScale: 1 - (1 - revealProgress) * (Theme.materialActive ? 0.06 : Theme.glassEnabled ? 0.025 : 0)

    function dismiss() {
        if (!visible || closing) return
        closing = true
        finishExit()
    }
    function finishExit() {
        if (closing && revealProgress === 0) visible = false
    }
    function togglePanel() {
        if (visible && !closing) dismiss()
        else {
            closing = false
            visible = true
        }
    }
    onVisibleChanged: if (!visible) closing = false
    PopupReveal {
        id: reveal
        shown: panel.visible && !panel.closing
        animateExit: true
        onProgressChanged: if (progress === 0) Qt.callLater(panel.finishExit)
    }
    contentItem.enabled: !closing
    mask: Region { item: panel.closing ? null : panel.contentItem }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: panel.dismiss()
    }
}
