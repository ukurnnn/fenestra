import QtQuick
import Quickshell
import Quickshell.Wayland

// A static, click-through background. Releasing the last variant restores
// the desktop underneath without changing the wallpaper service or its files.
Variants {
    property bool active: false
    model: active ? Quickshell.screens : []

    PanelWindow {
        required property ShellScreen modelData
        screen: modelData
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "fenestra-silk"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        color: "transparent"
        mask: Region {}
        Silk { anchors.fill: parent }
    }
}
