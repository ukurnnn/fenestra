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
    WlrLayershell.keyboardFocus: !visible || closing ? WlrKeyboardFocus.None : keyboardRequested ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    // Request initial keyboard focus for shortcuts (including clipboard search),
    // then immediately relinquish exclusivity once the compositor grants it.
    property Item interactionItem: null
    property real interactionRadius: 0
    readonly property bool nativeBackdropActive: nativeBackdrop.engaged
    readonly property bool nativeBackdropRequested: nativeBackdrop.layerRequested
    NativePanelBackdrop {
        id: nativeBackdrop
        host: panel
        target: panel.interactionItem
        cornerRadius: panel.interactionRadius
        presenting: panel.revealProgress > 0
    }
    readonly property bool keyboardActive: !!contentItem.Window.window?.active
    property bool keyboardRequested: false
    property bool pointerFocused: false
    property bool closing: false
    readonly property real revealProgress: reveal.progress
    // Keep card layout and anchor geometry stable; only presentation moves.
    readonly property real popupScale: nativeBackdrop.requested ? 1 : 1 - (1 - reveal.spatialProgress)
        * Theme.motionIntensity * (Theme.materialActive ? 0.07 : Theme.glassEnabled ? 0.025 : 0)
    readonly property real popupTravel: (1 - reveal.spatialProgress) * Theme.motionIntensity
        * (Theme.materialActive ? 18 : 10)

    function dismiss() {
        if (!visible || closing) return
        closing = true
        keyboardRequested = false
        activationTimeout.stop()
        initialHandoff.stop()
        focusLost.stop()
        finishExit()
    }
    function finishExit() {
        if (closing && revealProgress === 0) visible = false
    }
    function showPanel() {
        keyboardRequested = true
        focusLost.stop()
        pointerFocused = false
        closing = false
        visible = true
        initialHandoff.restart()
        activationTimeout.restart()
    }
    // Keep the source identity across a native hide/show during migration.
    // The record survives destruction of its QObject, so a reconnect with the
    // same name cannot reclaim the old popup.
    property var invocation: null
    readonly property string invokedOutput: visible ? (invocation?.name ?? "") : ""

    // Pin the actual output before mapping. A live binding to focusedScreen
    // would move the popup to another output when this one vanishes.
    function openOn(output) {
        const chosen = output ?? MonitorLayouts.target
        if (!chosen || !Quickshell.screens.includes(chosen)) return
        invocation = { output: chosen, name: chosen.name }
        if (screen !== chosen) screen = chosen
        showPanel()
    }
    function closeIfOriginGone() {
        // Unmap now; an exit animation on a fallback output would appear on the wrong screen.
        if (invocation && !Quickshell.screens.includes(invocation.output)) visible = false
    }
    Connections {
        target: Quickshell
        function onScreensChanged() { panel.closeIfOriginGone() }
    }
    function togglePanel() {
        if (visible && !closing) dismiss()
        else openOn(MonitorLayouts.target)
    }
    // Quickshell's contentItem lives *under* the native QQuickRootItem.
    // On a fresh layer with no input field, the compositor can leave focus
    // on that native root, outside the subtree that receives our Keys events.
    function ensureInitialFocus() {
        const win = contentItem.Window.window
        if (!visible || closing || !win?.active) return
        if (!win.activeFocusItem || win.activeFocusItem === win.contentItem)
            contentItem.forceActiveFocus(Qt.PopupFocusReason)
    }
    onVisibleChanged: {
        if (!visible) {
            closing = false
            keyboardRequested = false
            pointerFocused = false
            activationTimeout.stop()
            initialHandoff.stop()
            focusLost.stop()
        } else {
            if (!invocation && screen) invocation = { output: screen, name: screen.name }
            else closeIfOriginGone()
            Qt.callLater(ensureInitialFocus)
        }
    }
    onClosingChanged: if (!closing && visible) Qt.callLater(ensureInitialFocus)
    Connections {
        target: panel.contentItem.Window.window
        function onActiveChanged() {
            if (!panel.visible || panel.closing) return
            if (panel.contentItem.Window.window?.active) {
                focusLost.stop()
                if (panel.keyboardRequested) Qt.callLater(panel.releaseKeyboard)
                else if (!initialHandoff.running) panel.pointerFocused = true
            } else if (panel.pointerFocused && !panel.keyboardRequested) {
                // A bar click may have taken focus on press and will toggle
                // the same popup on release. Let that click complete first.
                focusLost.restart()
            }
        }
        function onActiveFocusItemChanged() { Qt.callLater(panel.ensureInitialFocus) }
    }
    function releaseKeyboard() {
        ensureInitialFocus()
        keyboardRequested = false
        activationTimeout.stop()
    }
    // Slow or nested compositors may emit several native focus changes while
    // committing the layer's initial keyboard mode. Do not treat them as
    // pointer focus until the handoff settles.
    Timer { id: initialHandoff; interval: 350 }
    Timer {
        id: focusLost
        interval: 180
        onTriggered: if (!panel.keyboardActive && panel.visible && !panel.closing) panel.dismiss()
    }
    // A native click inside the card establishes on-demand keyboard ownership.
    // Compositors may restore the previous application after the initial
    // activation pulse; don't treat that automatic transition as a dismissal.
    TapHandler {
        target: null
        acceptedButtons: Qt.AllButtons
        onPressedChanged: if (pressed) panel.pointerFocused = true
    }
    Timer {
        id: activationTimeout
        interval: 250
        onTriggered: panel.releaseKeyboard()
    }
    PopupReveal {
        id: reveal
        shown: panel.visible && !panel.closing
        animateExit: true
        onProgressChanged: if (progress === 0) Qt.callLater(panel.finishExit)
    }
    // A focused slider, button or text field gets the first chance to consume
    // Escape. If it doesn't, normal key propagation reaches the root item.
    contentItem.Keys.onEscapePressed: panel.dismiss()
    contentItem.enabled: !closing
    // A fullscreen layer is only a positioning canvas. The Wayland input
    // region is limited to the card, so outside presses reach other surfaces.
    mask: Region {
        item: panel.visible && !panel.closing ? panel.interactionItem : null
        radius: panel.interactionRadius
    }
}
