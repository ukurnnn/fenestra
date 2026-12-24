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
    // mapToItem() is not itself a binding on ancestor positions. A visible
    // popup must follow the actual bar cell when its group scrolls or reparents.
    readonly property Item anchorButton: host.visible && side && button?.visible ? button : null
    readonly property Item anchorRoot: anchorButton?.Window.window?.contentItem ?? null
    TransformWatcher {
        id: triggerGeometry
        a: surface.anchorRoot
        b: surface.anchorButton
    }
    function mapOrigin(_transformRevision) {
        if (!anchorButton || !anchorRoot) return Qt.point(parent.width / 2, parent.height / 2)
        return anchorButton.mapToItem(anchorRoot, anchorButton.width / 2, anchorButton.height / 2)
    }
    readonly property point originPoint: mapOrigin(triggerGeometry.transform)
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
    // The Qt software scene graph can lose a layer's paint after an item
    // is translated on mixed-DPR outputs. Preserve the existing scale/fade
    // fallback there; GPU renderers retain the directional slide. Don't leave
    // an identity Translate in the software scene graph either.
    readonly property bool directionalMotion: GraphicsInfo.api !== GraphicsInfo.Software
        && GraphicsInfo.api !== GraphicsInfo.Unknown
    transform: directionalMotion ? [travelTransform] : []
    property Translate travelTransform: Translate {
        x: surface.side === "left" ? -surface.host.popupTravel
            : surface.side === "right" ? surface.host.popupTravel : 0
        y: surface.side === "top" ? -surface.host.popupTravel
            : surface.side === "bottom" ? surface.host.popupTravel
            : !surface.side ? surface.host.popupTravel * 0.5 : 0
    }
    radius: Theme.popupRadius
    base: Theme.glassPanel
    edge: Theme.glassBorderStrong
    borderWidth: 1
    highlight: true
    animateColor: true
}
