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
    // A perpendicular island can sit under a card anchored near the end of
    // the rail. Leave the actual trigger accessible on every edge.
    readonly property string islandEdge: MonitorLayouts.edge(host.screen, "island")
    readonly property int islandInset: islandEdge ? MonitorLayouts.islandThickness(host.screen) : 0
    function margin(edge) {
        return 8 + (side === edge ? host.barInset : 0) + (islandEdge === edge ? islandInset : 0)
    }
    readonly property int availableLeft: margin("left")
    readonly property int availableTop: margin("top")
    readonly property int availableRight: parent.width - margin("right")
    readonly property int availableBottom: parent.height - margin("bottom")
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
    width: Math.max(1, Math.min(availableRight - availableLeft, preferredWidth * Theme.popupWidthScale))
    height: Math.max(1, Math.min(availableBottom - availableTop, preferredHeight))
    x: side === "left" ? availableLeft : side === "right" ? availableRight - width
       : Math.round(Math.max(availableLeft, Math.min(availableRight - width, originPoint.x - width / 2)))
    y: side === "top" ? availableTop : side === "bottom" ? availableBottom - height
       : Math.round(Math.max(availableTop, Math.min(availableBottom - height, originPoint.y - height / 2)))
    transformOrigin: !side ? Item.Center : vertical ? (side === "left" ? Item.Left : Item.Right)
                              : (side === "bottom" ? Item.Bottom : Item.Top)
    opacity: host.nativeBackdropActive ? 1 : host.revealProgress
    contentOpacity: host.nativeBackdropActive ? host.revealProgress : 1
    scale: host.popupScale
    transform: Translate {
        x: surface.side === "left" ? -surface.host.popupTravel
            : surface.side === "right" ? surface.host.popupTravel : 0
        y: surface.side === "top" ? -surface.host.popupTravel
            : surface.side === "bottom" ? surface.host.popupTravel
            : !surface.side ? surface.host.popupTravel * 0.5 : 0
    }
    radius: Theme.popupRadius
    materialKind: "panel"
    compositorGlass: host.nativeBackdropActive
    base: Theme.glassPanel
    edge: Theme.glassBorderStrong
    borderWidth: 1
    highlight: true
    animateColor: true
}
