import QtQuick

// The existing top-notch shader (or its Shape fallback) in edge-local coordinates.
// Only the paint rotates. Content, hit targets, and popup anchors stay upright.
Item {
    id: root
    required property string attachedEdge
    readonly property bool verticalEdge: attachedEdge === "left" || attachedEdge === "right"
    readonly property real radius: 20
    readonly property real notchFlare: 10
    readonly property real shoulder: Math.min(notchFlare, (verticalEdge ? height : width) / 4,
                                               (verticalEdge ? width : height) / 2)
    property alias blurBody: body
    property alias blurBridge: bridge

    GlassSurface {
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        width: root.verticalEdge ? root.height : root.width
        height: root.verticalEdge ? root.width : root.height
        rotation: root.attachedEdge === "bottom" ? 180 : root.attachedEdge === "left" ? -90
            : root.attachedEdge === "right" ? 90 : 0
        radius: root.radius
        materialKind: "chrome"
        notch: true
        notchFlare: root.notchFlare
        base: Theme.barSurfaceTint(Theme.glassIsland)
        edge: Theme.glassEdge
        borderWidth: 1
        highlight: true
        animateColor: false
    }

    // A conservative compositor blur union, in unrotated window coordinates.
    // The thin concave shoulder tips receive tint but no backdrop blur. Never
    // request blur in the transparent cutouts outside the painted silhouette.
    Item {
        id: body
        x: root.verticalEdge ? 0 : root.shoulder
        y: root.verticalEdge ? root.shoulder : 0
        width: root.verticalEdge ? root.width : Math.max(0, root.width - 2 * x)
        height: root.verticalEdge ? Math.max(0, root.height - 2 * y) : root.height
    }
    Item {
        id: bridge
        width: root.verticalEdge ? body.width / 2 : body.width
        height: root.verticalEdge ? body.height : body.height / 2
        x: body.x + (root.attachedEdge === "right" ? body.width - width : 0)
        y: body.y + (root.attachedEdge === "bottom" ? body.height - height : 0)
    }
}
