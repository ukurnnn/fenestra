import QtQuick
import Quickshell

// Use a keyboard-owning layer even for bar-attached surfaces. A native
// popup on a non-interactive layer can grab the pointer without getting Esc.
PopupPanel {
    id: popup
    property Item triggerItem: null
    // Keep the source identity across a native hide/show during migration.
    // The record survives destruction of its QObject, so a reconnect with the
    // same name cannot reclaim the old keyboard grab.
    property var invocation: null
    readonly property string invokedOutput: visible ? (invocation?.name ?? "") : ""

    // Pin the actual output before mapping. A live binding to focusedScreen
    // would move the exclusive grab to another output when this one vanishes.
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
        // Unmap now; an exit animation on a fallback output would retain focus.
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
