pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "."
import "menuparts" as MenuParts

PanelWindow {
    id: root
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    visible: false
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-thememenu"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? menuBox : null; radius: menuBox.radius }
    }

    IpcHandler { target: "thememenu"; function toggle(): void { root.visible = !root.visible } }
    onVisibleChanged: if (visible) menuBox.openPicker()
    MouseArea { anchors.fill: parent; onClicked: root.visible = false }
    MenuParts.StylePicker {
        id: menuBox
        anchors.centerIn: parent
        width: Math.max(1, Math.min(root.width - 24, 450 * Math.max(1, FontConfig.scale * 0.85)))
        height: implicitHeight
        onDismissed: root.visible = false
    }
}
