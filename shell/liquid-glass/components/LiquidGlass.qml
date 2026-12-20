pragma ComponentBehavior: Bound
import QtQuick

// A panel with a native translucent backing, or a refracting lens when an
// independent item from this window is available. Children never enter the capture.
Item {
    id: root
    default property alias contentData: contentContainer.data

    // Use one shared source for adjacent panels, or pass an item for a single lens.
    property GlassSource source: null
    property Item backdropItem: null
    property real blurRadius: 8.5
    readonly property GlassSource capture: source ?? (localSource.item as GlassSource)
    property point sourceOffset: {
        const item = capture?.sourceItem
        if (!item || !parent) return Qt.point(0, 0)
        // Track the lens position explicitly. mapToItem alone doesn't notify on drag.
        return parent.mapToItem(item, x, y)
    }

    property real radius: Math.min(width, height) * 0.5
    property bool notch: false
    property real notchFlare: 12
    property real bubbleDiameter: 0
    property real gap: height * 0.15
    property real fusion: height * 0.24
    readonly property real extent: width + (bubbleDiameter > 0 ? gap + bubbleDiameter : 0)
    property bool shadow: true
    readonly property real padding: shadow ? Math.ceil(span * 0.55 + 3) : 0

    // Keep the bevel thin on large panels, proportional on small buttons.
    property real edgeThickness: Math.min(Math.max(24, radius * 0.63), Math.min(width, height) * 0.315)
    readonly property real span: Math.max(1, edgeThickness / 0.315)
    property real refractionStrength: 0.86 * span
    property real chromaticAberration: 0.029
    property real frost: 0.8
    property real shade: 0.225
    property real density: 1
    property color tintColor: Qt.rgba(1, 1, 1, 0.06)
    property color rimColor: "white"
    property color innerGlow: "transparent"
    property color underlay: "transparent"
    property real rimStrength: 1
    property real rimWidth: 1
    property real specularStrength: 1
    property real sweep: -1
    property real sweepOpacity: 0
    property bool interactiveLight: true
    property real lightPower: hover.hovered ? 1 : 0
    property point lightPosition: hover.point.position
    readonly property bool supported: GraphicsInfo.api !== GraphicsInfo.Software
                                      && shader.status !== ShaderEffect.Error
    Behavior on lightPower {
        enabled: root.interactiveLight
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }
    HoverHandler { id: hover; enabled: root.interactiveLight && root.visible }

    Loader {
        id: localSource
        active: !root.source && !!root.backdropItem && root.visible && root.supported
        visible: false
        sourceComponent: GlassSource {
            sourceItem: root.backdropItem
            blurRadius: root.blurRadius
        }
    }

    // Keep both sampler bindings valid while the texture loader is inactive
    // or is being released on a style change. No offscreen image is allocated.
    ShaderEffectSource { id: empty; visible: false }

    ShaderEffect {
        id: shader
        visible: root.supported && root.width > 0 && root.height > 0
        x: -root.padding
        y: -root.padding
        width: root.extent + 2 * root.padding
        height: root.height + 2 * root.padding
        property var backdrop: root.capture ?? empty
        property var blurred: root.capture?.blurred ?? empty
        property vector4d body: Qt.vector4d(root.width, root.height, root.radius, root.padding)
        property vector4d bubble: Qt.vector4d(root.bubbleDiameter * 0.5, root.gap, root.fusion, root.extent)
        property vector4d region: Qt.vector4d(root.sourceOffset.x, root.sourceOffset.y,
                                              root.capture?.w ?? 1, root.capture?.h ?? 1)
        property vector4d optics: Qt.vector4d(root.refractionStrength, root.chromaticAberration,
                                              root.frost, root.shade)
        property vector4d shine: Qt.vector4d(root.lightPosition.x, root.lightPosition.y,
                                             root.lightPower, root.specularStrength)
        property vector4d profile: Qt.vector4d(root.span, root.notch ? root.notchFlare : -1,
                                               root.capture?.sourceItem ? 1 : 0, root.rimWidth)
        property vector4d finish: Qt.vector4d(root.rimStrength, root.sweep, root.sweepOpacity, root.density)
        property color tint: root.tintColor
        property color rim: root.rimColor
        property color glow: root.innerGlow
        property color backing: root.underlay
        fragmentShader: Qt.resolvedUrl("../shaders/liquidglass.frag.qsb")
        onStatusChanged: if (status === ShaderEffect.Error) console.warn(log)
    }
    Item {
        id: contentContainer
        anchors.fill: parent
    }
}
