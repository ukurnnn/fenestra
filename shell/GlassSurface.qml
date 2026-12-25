import QtQuick
import QtQuick.Shapes

// The window and its content own input, focus and sizing. The glass is
// a single non-interactive shader over the compositor's transparent surface.
Item {
    id: root

    // Public styling API. Consumers may override any of these; geometry and
    // anchors stay with the consumer (no Layout assumptions here).
    property color base: Theme.glassPanel
    property color edge: Theme.glassEdge
    property color innerGlow: Theme.glassInnerGlow
    property real radius: 20
    readonly property real effectiveRadius: Theme.materialActive && !root.notch && root.radius > 0
        ? Math.min(width / 2, height / 2, height <= 56 ? height / 2 : 24) : root.radius
    property int borderWidth: 1
    property bool highlight: true
    property bool readingSurface: false
    // chrome: independent compact surface; panel: contrast-bounded reading
    // surface; nested: a thin film above an existing panel, never extra blur.
    property string materialKind: readingSurface ? "panel" : "chrome"
    property bool customReadingTint: false // caller has its own contrast-bounded film
    property bool compositorGlass: false
    readonly property bool nativeBackdrop: compositorGlass && glass && Theme.glassBlur
        && materialKind !== "nested"
    readonly property bool paintsSurface: base.a > 0 || borderWidth > 0 || highlight
    readonly property color glassFace: {
        if (!glass || !paintsSurface) return surfaceTint
        if (materialKind === "nested" || customReadingTint) return surfaceTint
        if (materialKind === "panel") return Theme.glassPanelBacking(nativeBackdrop)
        return Theme.glassChromeBacking(surfaceTint, nativeBackdrop)
    }
    readonly property real glassCoverage: glassFace.a
    // Чёлка/капля: поверхность притоплена к верхней кромке, верхние углы
    // вогнутые (вытекает сверху), нижние — обычное скругление.
    property bool notch: false
    property real notchFlare: 12

    property bool sheen: false
    property bool sheenActive: true
    property int sheenDuration: 950
    property real sheenOpacity: 0.28

    // Bar islands opt out; panels/popups opt in to keep the theme color fades.
    property bool animateColor: false

    // Стекло включается стилем темы; classic/material остаются сплошными.
    readonly property bool glass: Theme.glassEnabled
    readonly property bool shaderActive: glass && GraphicsInfo.api !== GraphicsInfo.Software
                                          && lens.status !== ShaderEffect.Error
                                          && visible && opacity > 0 && width > 0 && height > 0
                                          && paintsSurface
    default property alias content: contentLayer.data
    property alias contentOpacity: contentLayer.opacity

    // Animate the tint once, regardless of which rendering path is active.
    property color surfaceTint: base
    Behavior on surfaceTint {
        enabled: root.animateColor
        ColorAnimation { duration: Theme.motionEnter }
    }

    HoverHandler {
        id: hover
        enabled: root.interactive
        blocking: false
    }

    // Neighbours are assigned by the bar only for contiguous islands.
    // The left item owns the spring so both halves always agree.
    property GlassSurface leftIsland: null
    property GlassSurface rightIsland: null
    readonly property bool interactive: shaderActive && visible && highlight && Theme.motionEnabled
        && Theme.glassHighlightStrength > 0
    readonly property bool nearLeft: interactive && hover.hovered && hover.point.position.x < 26
    readonly property bool nearRight: interactive && hover.hovered && hover.point.position.x > width - 26
    readonly property real corner: Math.min(width/2, height/2, effectiveRadius)
    property real join: interactive && !nativeBackdrop && materialKind === "chrome" && rightIsland && rightIsland.interactive && !rightIsland.nativeBackdrop
        && (nearRight || rightIsland.nearLeft) ? 1 : 0
    Behavior on join {
        enabled: root.interactive && !!root.rightIsland
        NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.InOutCubic }
    }
    PointHandler {
        id: press
        enabled: root.interactive
        acceptedButtons: Qt.LeftButton
    }

    // No ShaderEffectSource, hidden windows or dynamic texture loaders here.
    ShaderEffect {
        id: lens
        // Reserve paint space only. The panel, input mask and blur region
        // keep their original bounds, even during open/close animations.
        readonly property real padding: root.notch || !root.highlight || root.materialKind === "nested" ? 0
            : Math.min(24, Math.ceil(0.14 * Math.min(root.width, root.height)))
        anchors.fill: parent
        anchors.margins: -padding
        visible: root.shaderActive
        enabled: false
        readonly property real span: Math.max(1, Math.min(root.width, root.height,
                                                   Math.max(24, root.effectiveRadius * 0.63) / 0.315))
        property real pressure: press.active ? 1 : 0
        Behavior on pressure {
            enabled: root.interactive
            NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic }
        }
        property real light: root.interactive && hover.hovered ? 1 : 0
        Behavior on light { enabled: root.interactive; NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }
        property real sweep: -1
        readonly property real sweepOpacity: openingSweep.running && Theme.motionEnabled
            ? 0.22 * root.sheenOpacity * Theme.motionIntensity : 0
        property vector4d joins: Qt.vector4d(root.leftIsland?.join ?? 0, root.join,
                                              root.leftIsland?.corner ?? 0, root.rightIsland?.corner ?? 0)
        property vector4d body: Qt.vector4d(root.width, root.height, root.effectiveRadius, padding)
        property vector4d shine: Qt.vector4d(hover.point.position.x, hover.point.position.y, Theme.motionIntensity * (light + 0.5 * pressure),
                                              root.highlight ? Theme.glassHighlightStrength : 0)
        property vector4d profile: Qt.vector4d(span, root.notch ? root.notchFlare : -1,
                                               Theme.glassPanelLightInk ? 1 : 0, root.borderWidth)
        property vector4d finish: Qt.vector4d(root.borderWidth > 0 ? Theme.glassBorderStrength : 0,
                                               sweep, sweepOpacity, Theme.glassManual ? Theme.glassManualCoverage : Theme.glassDensity)
        // x maps independent optical roles; y means the actual compositor
        // backing is present. No sampler is ever bound to a desktop image.
        property vector2d material: Qt.vector2d(root.materialKind === "nested" ? 2 : root.materialKind === "panel" ? 1 : 0,
                                               root.nativeBackdrop ? 1 : 0)
        property color tint: root.glassFace
        property color rim: root.edge
        property color glow: root.highlight ? root.innerGlow : "transparent"
        fragmentShader: Qt.resolvedUrl("liquid-glass/shaders/native.frag.qsb")
        NumberAnimation {
            id: openingSweep
            target: lens
            property: "sweep"
            from: -0.5
            to: 1.5
            duration: Theme.motionDuration(root.sheenDuration)
            easing.type: Easing.InOutSine
        }
    }

    // One finite glint per actual presentation. Resizes, pointer motion,
    // a palette reload, or enabling motion while already presented don't
    // restart it. Hidden surfaces and reduced motion stop immediately.
    readonly property bool sheenPresented: shaderActive && sheen && sheenActive && highlight
        && Theme.glassHighlightStrength > 0
    function syncSheen() {
        if (!sheenPresented || !Theme.motionEnabled) {
            openingSweep.stop()
            lens.sweep = -1
        } else if (lens.sweep === -1) {
            openingSweep.start()
        }
    }
    onSheenPresentedChanged: syncSheen()
    Component.onCompleted: syncSheen()
    Connections {
        target: Theme
        function onMotionEnabledChanged() {
            if (!Theme.motionEnabled) {
                openingSweep.stop()
                lens.sweep = -1
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: !root.notch && !root.shaderActive
        radius: root.effectiveRadius
        color: root.glassFace
        border.width: root.borderWidth
        border.color: root.edge
        Behavior on border.color {
            enabled: root.animateColor
            ColorAnimation { duration: Theme.motionEnter }
        }
        // The non-RHI path is an honest translucent film. A fine inner
        // lip still reads as glass on bright and dark scenes. Never imply
        // software rendering gives us access to the compositor framebuffer.
        Rectangle {
            anchors.fill: parent
            anchors.margins: Math.max(1, root.borderWidth)
            radius: Math.max(0, root.effectiveRadius - anchors.margins)
            visible: root.glass && root.highlight && root.borderWidth > 0
                && width > 0 && height > 0
            color: "transparent"
            border.width: 1
            border.color: Theme.glassSpec(0.17)
        }
    }

    // Замкнутый контур капли-чёлки (top attached к y=0, вогнутые верхние
    // скругления радиуса flare, нижние — радиуса r).
    function dropletPath(w, h, flare, r) {
        w = w === undefined ? root.width : w
        h = h === undefined ? root.height : h
        if (w <= 0 || h <= 0) return ""
        var f = Math.max(0, Math.min(flare === undefined ? root.notchFlare : flare,
                                    Math.min(w / 4, h / 2)))
        var rr = Math.max(0, Math.min(r === undefined ? root.effectiveRadius : r,
                                     Math.min(w / 2 - f, h / 2)))
        return "M 0 0 H " + w +
               " A " + f + " " + f + " 0 0 0 " + (w - f) + " " + f +
               " V " + (h - rr) +
               " A " + rr + " " + rr + " 0 0 1 " + (w - f - rr) + " " + h +
               " H " + (f + rr) +
               " A " + rr + " " + rr + " 0 0 1 " + f + " " + (h - rr) +
               " V " + f +
               " A " + f + " " + f + " 0 0 0 0 0 Z"
    }

    Shape {
        anchors.fill: parent
        visible: root.notch && !root.shaderActive
        ShapePath {
            fillColor: root.glassFace
            strokeColor: root.edge
            strokeWidth: root.borderWidth
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.notch ? root.dropletPath() : "" }
        }
    }

    Item {
        id: contentLayer
        anchors.fill: parent
        z: 7
    }
}
