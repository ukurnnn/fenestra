pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "."
import "menuparts" as MenuParts

PopupPanel {
    id: root
    WlrLayershell.namespace: "quickshell-thememenu"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? menuBox : null; radius: menuBox.radius }
    }

    IpcHandler { target: "thememenu"; function toggle(): void { root.togglePanel() } }
    onVisibleChanged: if (visible && !closing) menuBox.openPicker()
    onClosingChanged: if (visible && !closing) Qt.callLater(menuBox.openPicker)
    MenuParts.StylePicker {
        id: menuBox
        opacity: root.revealProgress
        scale: root.popupScale
        anchors.centerIn: parent
        width: Math.max(1, Math.min(root.width - 24, 450 * Math.max(1, FontConfig.scale * 0.85)))
        height: Math.max(1, Math.min(implicitHeight, root.height - 24))
        onDismissed: root.dismiss()
    }
}
