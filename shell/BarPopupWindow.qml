import QtQuick
import Quickshell

// Bar popups share the card-only input region and temporary focus request.
PopupPanel {
    id: popup
    property Item triggerItem: null
    function toggleFromBar(output) {
        const source = output ?? BarConfig.placement.screen
        if (visible && !closing && screen === source) dismiss()
        else openOn(source)
    }
    readonly property string barEdge: MonitorLayouts.edge(screen, "bar")
    readonly property int barInset: MonitorLayouts.inset(screen)
    exclusionMode: ExclusionMode.Ignore
}
