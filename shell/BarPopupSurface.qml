pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

GlassSurface {
    id: surface
    required property var host
    required property int preferredWidth
    required property real preferredHeight
    readonly property string side: host.barEdge
    readonly property bool vertical: side === "left" || side === "right"
    readonly property int inset: host.barInset
    readonly property var button: host.triggerItem
    readonly property point originPoint: {
        if (!side || !host.visible || !button || !button.visible || !button.Window.window)
            return Qt.point(parent.width / 2, parent.height / 2)
        return button.mapToItem(button.Window.window.contentItem, button.width / 2, button.height / 2)
    }
    // Descendant controls still win hit-testing. Empty card space must never
    // behave like the dismissible backdrop (including secondary clicks).
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    width: Math.max(1, Math.min(parent.width - 16 - (vertical ? inset : 0), preferredWidth * Theme.popupWidthScale))
    height: Math.max(1, Math.min(parent.height - 16 - (vertical ? 0 : inset), preferredHeight))
    x: side === "left" ? inset + 8 : side === "right" ? parent.width - width - inset - 8
       : Math.round(Math.max(8, Math.min(parent.width - width - 8, originPoint.x - width / 2)))
    y: !side ? Math.round((parent.height - height) / 2)
       : side === "bottom" ? parent.height - height - inset - 8 : !vertical ? inset + 8
       : Math.round(Math.max(8, Math.min(parent.height - height - 8, originPoint.y - height / 2)))
    transformOrigin: !side ? Item.Center : vertical ? (side === "left" ? Item.Left : Item.Right)
                              : (side === "bottom" ? Item.Bottom : Item.Top)
    opacity: host.revealProgress
    scale: host.popupScale
    radius: Theme.popupRadius
    base: Theme.glassPanel
    edge: Theme.glassBorderStrong
    borderWidth: 1
    highlight: true
    animateColor: true
}
