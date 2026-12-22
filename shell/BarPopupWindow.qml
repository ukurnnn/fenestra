import QtQuick
import Quickshell

// Use a keyboard-owning layer even for bar-attached surfaces. A native
// popup on a non-interactive layer can grab the pointer without getting Esc.
PopupPanel {
    id: popup
    property Item triggerItem: null
    property string invokedOutput: ""
    screen: (invokedOutput ? Quickshell.screens.find(s => s.name === invokedOutput) : null)
            ?? CompositorService.focusedScreen

    // Pointer opens stay on the initiating surface, even when keyboard focus
    // is on another display. Keyboard opens snapshot the focused display.
    function openOn(output) {
        invokedOutput = (output ?? CompositorService.focusedScreen)?.name ?? ""
        showPanel()
    }
    function toggleFromBar() {
        if (visible && !closing) dismiss()
        else openOn(BarConfig.placement.screen)
    }
    onVisibleChanged: {
        if (!visible) invokedOutput = ""
        else if (!invokedOutput) invokedOutput = CompositorService.focusedScreen?.name ?? ""
    }
    readonly property string barEdge: BarConfig.edgeOn(screen)
    readonly property int barInset: barEdge ? BarConfig.panelThickness : 0
    exclusionMode: ExclusionMode.Ignore
}
