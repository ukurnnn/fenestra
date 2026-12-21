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
    property bool compositorGlass: false
    // Чёлка/капля: поверхность притоплена к верхней кромке, верхние углы
    // вогнутые (вытекает сверху), нижние — обычное скругление.
    property bool notch: false
    property real notchFlare: 12

    property bool sheen: false
    property bool sheenActive: true
    property int sheenDuration: 8000
    property int sheenPause: 4500
    property real sheenOpacity: 0.28

    // Bar islands opt out; panels/popups opt in to keep the theme color fades.
    property bool animateColor: false

    // Стекло включается стилем темы; classic/material остаются сплошными.
    readonly property bool glass: Theme.glassEnabled
    readonly property bool shaderActive: glass && GraphicsInfo.api !== GraphicsInfo.Software
                                          && lens.status !== ShaderEffect.Error
                                          && width > 0 && height > 0
                                          && (base.a > 0 || borderWidth > 0 || highlight)
    default property alias content: contentLayer.data

    // Animate the tint once, regardless of which rendering path is active.
    property color surfaceTint: base
    Behavior on surfaceTint {
        enabled: root.animateColor
        ColorAnimation { duration: Theme.motionFade }
    }

    HoverHandler {
        id: hover
        enabled: root.visible && root.shaderActive && root.highlight && !Theme.reducedMotion
        blocking: false
    }

    // Neighbours are assigned by the bar only for contiguous islands.
    // The left item owns the spring so both halves always agree.
    property GlassSurface leftIsland: null
    property GlassSurface rightIsland: null
    readonly property bool interactive: shaderActive && visible && highlight && Theme.sheenEnabled && !Theme.reducedMotion
    readonly property bool nearLeft: interactive && hover.hovered && hover.point.position.x < 26
    readonly property bool nearRight: interactive && hover.hovered && hover.point.position.x > width - 26
    readonly property real corner: Math.min(width/2, height/2, effectiveRadius)
    property real join: interactive && rightIsland && rightIsland.interactive
        && (nearRight || rightIsland.nearLeft) ? 1 : 0
    Behavior on join {
        enabled: root.interactive && !!root.rightIsland
        SpringAnimation { spring: 4; damping: 0.40; epsilon: 0.002 }
    }
    PointHandler {
        id: press
        enabled: root.interactive
        acceptedButtons: Qt.LeftButton
    }

    // No ShaderEffectSource, hidden windows or dynamic texture loaders here.
    // In particular, opening the launcher animates its height from zero.
    ShaderEffect {
        id: lens
        // Reserve paint space only. The panel, input mask and blur region
        // keep their original bounds, even during open/close animations.
        readonly property real padding: root.notch || !root.highlight ? 0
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
            SpringAnimation { spring: 5; damping: 0.34; epsilon: 0.001 }
        }
        property real light: hover.hovered ? 1 : 0
        Behavior on light { NumberAnimation { duration: Theme.motionFade; easing.type: Easing.OutCubic } }
        property real sweep: -1
        readonly property real sweepOpacity: root.sheen && root.sheenActive && Theme.sheenEnabled && !Theme.reducedMotion
                                              ? 0.18 * root.sheenOpacity : 0
        property vector4d joins: Qt.vector4d(root.leftIsland?.join ?? 0, root.join,
                                              root.leftIsland?.corner ?? 0, root.rightIsland?.corner ?? 0)
        property vector4d body: Qt.vector4d(root.width, root.height, root.effectiveRadius, padding)
        property vector4d shine: Qt.vector4d(hover.point.position.x, hover.point.position.y, light + 0.5 * pressure,
                                              root.highlight ? Theme.glassHighlightStrength : 0)
        property vector4d profile: Qt.vector4d(span, root.notch ? root.notchFlare : -1,
                                               Theme.fg.hslLightness, root.borderWidth)
        property vector4d finish: Qt.vector4d(root.borderWidth > 0 ? Theme.glassBorderStrength : 0,
                                               sweep, sweepOpacity, Theme.glassDensity)
        property vector2d material: Qt.vector2d(root.readingSurface ? 1 : 0, root.compositorGlass ? 1 : 0)
        property color tint: root.surfaceTint
        property color rim: root.edge
        property color glow: root.highlight ? root.innerGlow : "transparent"
        fragmentShader: Qt.resolvedUrl("liquid-glass/shaders/native.frag.qsb")
        SequentialAnimation on sweep {
            running: lens.visible && lens.sweepOpacity > 0 && lens.shine.w > 0 && root.opacity > 0
            loops: Animation.Infinite
            NumberAnimation {
                from: -0.5
                to: 1.5
                duration: root.sheenDuration
                easing.type: Easing.InOutSine
            }
            PauseAnimation { duration: root.sheenPause }
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: !root.notch && !root.shaderActive
        radius: root.effectiveRadius
        color: root.readingSurface && root.glass
            ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, Math.min(1, 0.53 + 0.36 * Theme.glassDensity)) : root.surfaceTint
        border.width: root.borderWidth
        border.color: root.edge
        Behavior on border.color {
            enabled: root.animateColor
            ColorAnimation { duration: Theme.motionFade }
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
            fillColor: root.surfaceTint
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
