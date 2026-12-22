import QtQuick
import Quickshell

// Use a keyboard-owning layer even for bar-attached surfaces. A native
// popup on a non-interactive layer can grab the pointer without getting Esc.
PopupPanel {
    id: popup
    property Item triggerItem: null
    readonly property string barEdge: BarConfig.edgeOn(screen)
    readonly property int barInset: barEdge ? BarConfig.panelThickness : 0
    exclusionMode: ExclusionMode.Ignore
}
