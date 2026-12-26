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
    // Consumers with a native geometry-only reveal pass the animation's
    // logical progress here, independently of the visible optical plate.
    property bool presenting: target?.opacity > 0
    readonly property Item coordinateSpace: host?.contentItem ?? null
    readonly property bool fromRight: host && !host.anchors.left && host.anchors.right
    readonly property bool fromBottom: host && !host.anchors.top && host.anchors.bottom
    readonly property string layerNamespace: legacySettings ? "fenestra-controlcenter-glass"
        : "fenestra-liquid-glass-v2-r" + transformedRadius

    TransformWatcher {
        id: geometryWatcher
        // Window not mapped or unsupported compositor: no transform work.
        a: root.requested && root.host?.visible ? root.coordinateSpace : null
        b: root.requested && root.host?.visible ? root.target : null
    }
    function mappedBounds(_revision) {
        if (!requested || !host?.visible || !coordinateSpace || !target || !target.visible
            || target.width <= 0 || target.height <= 0) return Qt.rect(0, 0, 0, 0)
        return target.mapToItem(coordinateSpace, 0, 0, target.width, target.height)
    }
    readonly property rect rawBounds: mappedBounds(geometryWatcher.transform)
    readonly property rect bounds: {
        // Integer edges avoid redundant Wayland commits when subpixel transforms
        // settle. Derive width from the rounded right edge, not separately.
        const left = Math.round(rawBounds.x), top = Math.round(rawBounds.y)
        return Qt.rect(left, top, Math.round(rawBounds.x + rawBounds.width) - left,
            Math.round(rawBounds.y + rawBounds.height) - top)
    }
    readonly property int transformedRadius: {
        if (!target || target.width <= 0 || target.height <= 0) return 0
        const scale = Math.min(rawBounds.width / target.width, rawBounds.height / target.height)
        const logical = Math.max(0, Math.min(cornerRadius, target.width / 2, target.height / 2))
        // Conservative rounding never refracts pixels outside a rounded card.
        return Math.max(0, Math.min(256, Math.ceil(logical * scale - 0.0001)))
    }
    // A clipped child of an inset host must never project glass outside
    // that host. An output-sized host is different: keep the complete lens
    // geometry across the boundary and let Niri crop the final framebuffer.
    readonly property bool spansX: !!host?.screen && host.anchors.left && host.anchors.right
        && host.margins.left === 0 && host.margins.right === 0
        && coordinateSpace.width === host.screen.width
    readonly property bool spansY: !!host?.screen && host.anchors.top && host.anchors.bottom
        && host.margins.top === 0 && host.margins.bottom === 0
        && coordinateSpace.height === host.screen.height
    function fitsAxis(start, length, extent, spansOutput) {
        if (length <= 0 || length > extent || start >= extent || start + length <= 0) return false
        return spansOutput || (start >= 0 && start + length <= extent)
    }
    // A positive margin from the opposite edge would make layer-shell
    // shrink the configured size to the remaining space. Anchor the
    // overshooting side itself, with a negative margin, in the same commit.
    readonly property bool anchorRight: fromRight || (spansX && bounds.x + bounds.width > coordinateSpace.width)
    readonly property bool anchorBottom: fromBottom || (spansY && bounds.y + bounds.height > coordinateSpace.height)
    readonly property bool geometryEligible: requested && host?.visible === true && !!host.screen && target?.visible === true
        && presenting && host.WlrLayershell.layer === WlrLayer.Overlay
        && (host.anchors.left || host.anchors.right) && (host.anchors.top || host.anchors.bottom)
        && fitsAxis(bounds.x, bounds.width, coordinateSpace.width, spansX)
        && fitsAxis(bounds.y, bounds.height, coordinateSpace.height, spansY)

    // Namespace is fixed by the Wayland layer-surface constructor. If the
    // capability switches from legacy Settings-only to v2, or a displayed
    // radius changes, retire the old layer before constructing its successor.
    // Normal native reveals keep an unscaled radius and only translate, so
    // this is not a per-frame animation/remapping operation.
    property string mappedNamespace: ""
    property int mappingGeneration: 0
    function reconcileNamespace() {
        if (geometryEligible && mappedNamespace === layerNamespace) return
        mappedNamespace = ""
        const generation = ++mappingGeneration
        if (!geometryEligible) return
        Qt.callLater(() => {
            if (generation === mappingGeneration && geometryEligible)
                mappedNamespace = layerNamespace
        })
    }
    onGeometryEligibleChanged: reconcileNamespace()
    onLayerNamespaceChanged: reconcileNamespace()
    Component.onCompleted: reconcileNamespace()
    // Distinguish the requested backing from one whose QML window has
    // configured at least once at the card's dimensions. Suppress ordinary
    // blur during creation to avoid stacking the two background effects.
    readonly property bool layerRequested: backingLoader.active
    readonly property bool engaged: layerRequested && backingLoader.item?.configuredForCard === true

    LazyLoader {
        id: backingLoader
        active: root.geometryEligible && root.mappedNamespace === root.layerNamespace
        PanelWindow {
            id: backing
            screen: root.host.screen
            anchors { top: !root.anchorBottom; bottom: root.anchorBottom; left: !root.anchorRight; right: root.anchorRight }
            margins {
                left: root.anchorRight ? 0 : root.host.margins.left + root.bounds.x
                right: root.anchorRight ? root.host.margins.right + root.coordinateSpace.width - root.bounds.x - root.bounds.width : 0
                top: root.anchorBottom ? 0 : root.host.margins.top + root.bounds.y
                bottom: root.anchorBottom ? root.host.margins.bottom + root.coordinateSpace.height - root.bounds.y - root.bounds.height : 0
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
            property bool configuredForCard: false
            function markConfigured() {
                // Latch the initial size. Do not flicker between glass and
                // fallback while the compositor configures later translations/resizes.
                if (visible && width === root.bounds.width && height === root.bounds.height)
                    configuredForCard = true
            }
            onVisibleChanged: markConfigured()
            onWidthChanged: markConfigured()
            onHeightChanged: markConfigured()
            Component.onCompleted: {
                // The namespace is a construction-time layer-shell property.
                backing.WlrLayershell.namespace = root.mappedNamespace
                backing.visible = true
                Qt.callLater(backing.markConfigured)
            }
        }
    }
}
