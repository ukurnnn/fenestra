import QtQuick
import Quickshell

// Bar popups share the card-only input region and temporary focus request.
PopupPanel {
    id: popup
    property Item triggerItem: null
    // Keep the source identity across a native hide/show during migration.
    // The record survives destruction of its QObject, so a reconnect with the
    // same name cannot reclaim the old popup.
    property var invocation: null
    readonly property string invokedOutput: visible ? (invocation?.name ?? "") : ""

    // Pin the actual output before mapping. A live binding to focusedScreen
    // would move the popup to another output when this one vanishes.
    function openOn(output) {
        const chosen = output ?? CompositorService.focusedScreen
        if (!chosen || !Quickshell.screens.includes(chosen)) return
        invocation = { output: chosen, name: chosen.name }
        if (screen !== chosen) screen = chosen
        showPanel()
    }
    function togglePanel() {
        if (visible && !closing) dismiss()
        else openOn(CompositorService.focusedScreen)
    }
    function toggleFromBar() {
        if (visible && !closing) dismiss()
        else openOn(BarConfig.placement.screen)
    }
    function closeIfOriginGone() {
        // Unmap now; an exit animation on a fallback output would appear on the wrong screen.
        if (invocation && !Quickshell.screens.includes(invocation.output)) visible = false
    }
    onVisibleChanged: {
        if (!visible) return
        if (!invocation && screen) invocation = { output: screen, name: screen.name }
        else closeIfOriginGone()
    }
    Connections {
        target: Quickshell
        function onScreensChanged() { popup.closeIfOriginGone() }
    }
    readonly property string barEdge: BarConfig.edgeOn(screen)
    readonly property int barInset: barEdge ? BarConfig.panelThickness : 0
    exclusionMode: ExclusionMode.Ignore
}
