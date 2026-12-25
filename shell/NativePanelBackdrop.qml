pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

// Niri-glass refracts the geometry of the layer, not a wl_background_effect
// blur mask. Put a bounded, non-interactive Top surface behind an Overlay
// card. Keep the original Overlay responsible for input, content and focus.
// This helper is for a single rounded card on an edge-anchored Overlay only.
Scope {
    id: root
    required property var host
    required property Item target
    required property real cornerRadius
    property bool requested: Theme.nativeGlassAvailable
    property bool legacySettings: false
    readonly property Item coordinateSpace: host?.contentItem ?? null
    readonly property bool fromRight: host && !host.anchors.left && host.anchors.right
    readonly property bool fromBottom: host && !host.anchors.top && host.anchors.bottom
    readonly property string layerNamespace: legacySettings ? "fenestra-controlcenter-glass"
        : "fenestra-liquid-glass-v2-r" + Math.max(0, Math.min(256, Math.round(cornerRadius)))

    TransformWatcher {
        id: geometryWatcher
        // Window not mapped or unsupported compositor: no transform work.
        a: root.requested && root.host?.visible ? root.coordinateSpace : null
        b: root.requested && root.host?.visible ? root.target : null
    }
    function mappedBounds(_revision) {
        if (!requested || !host?.visible || !coordinateSpace || !target || !target.visible
            || target.width <= 0 || target.height <= 0) return Qt.rect(0, 0, 0, 0)
        const rect = target.mapToItem(coordinateSpace, 0, 0, target.width, target.height)
        // Integer edges avoid redundant Wayland commits when subpixel transforms
        // settle. Derive width from the rounded right edge, not separately.
        const left = Math.round(rect.x), top = Math.round(rect.y)
        return Qt.rect(left, top, Math.round(rect.x + rect.width) - left,
            Math.round(rect.y + rect.height) - top)
    }
    readonly property rect bounds: mappedBounds(geometryWatcher.transform)
    readonly property bool engaged: requested && host?.visible === true && !!host.screen && target?.visible === true
        && target.opacity > 0 && host.WlrLayershell.layer === WlrLayer.Overlay
        && (host.anchors.left || host.anchors.right) && (host.anchors.top || host.anchors.bottom)
        && bounds.width > 0 && bounds.height > 0 && bounds.x >= 0 && bounds.y >= 0
        && bounds.x + bounds.width <= coordinateSpace.width && bounds.y + bounds.height <= coordinateSpace.height

    LazyLoader {
        id: backingLoader
        active: root.engaged
        PanelWindow {
            id: backing
            screen: root.host.screen
            anchors { top: !root.fromBottom; bottom: root.fromBottom; left: !root.fromRight; right: root.fromRight }
            margins {
                left: root.fromRight ? 0 : root.bounds.x
                right: root.fromRight ? root.coordinateSpace.width - root.bounds.x - root.bounds.width : 0
                top: root.fromBottom ? 0 : root.bounds.y
                bottom: root.fromBottom ? root.coordinateSpace.height - root.bounds.y - root.bounds.height : 0
            }
            implicitWidth: Math.max(1, root.bounds.width)
            implicitHeight: Math.max(1, root.bounds.height)
            exclusiveZone: 0
            exclusionMode: root.host.exclusionMode
            color: "transparent"
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            visible: false
            Component.onCompleted: {
                // The namespace is a construction-time layer-shell property.
                backing.WlrLayershell.namespace = root.layerNamespace
                backing.visible = true
            }
        }
    }
}
