import QtQuick
import QtQuick.Shapes
import "liquid-glass/components" as Glass

// Keep the public surface API and the original solid rendering for classic
// and obsidian. A source must be a separate layer of the same QQuickWindow.
Item {
    id: root

    // Public styling API. Consumers may override any of these; geometry and
    // anchors stay with the consumer (no Layout assumptions here).
    property color base: Theme.glassPanel
    property color edge: Theme.glassEdge
    property color innerGlow: Theme.glassInnerGlow
    property real radius: 20
    readonly property real effectiveRadius: Theme.obsidianActive ? Theme.uiRadius : root.radius
    property int borderWidth: 1
    property bool highlight: true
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

    // Стекло включается стилем темы; classic/obsidian остаются сплошными.
    readonly property bool glass: Theme.glassEnabled && !Theme.obsidianActive
    property alias backdropItem: lens.backdropItem
    property alias glassSource: lens.source
    readonly property bool shaderActive: glass && lens.supported
                                          && (base.a > 0 || borderWidth > 0 || highlight)
    default property alias content: contentLayer.data

    // Animate the tint once, regardless of which rendering path is active.
    property color surfaceTint: base
    Behavior on surfaceTint {
        enabled: root.animateColor
        ColorAnimation { duration: 180 }
    }

    Glass.LiquidGlass {
        id: lens
        anchors.fill: parent
        visible: root.shaderActive
        radius: root.effectiveRadius
        notch: root.notch
        notchFlare: root.notchFlare
        tintColor: root.surfaceTint
        rimColor: root.edge
        innerGlow: root.highlight ? root.innerGlow : "transparent"
        // A modal over transparent QML content must obscure the original text.
        underlay: root.backdropItem ? Theme.bg : "transparent"
        sourceOffset: {
            const item = lens.capture?.sourceItem
            if (!item || !root.parent) return Qt.point(0, 0)
            return root.parent.mapToItem(item, root.x, root.y)
        }
        rimWidth: root.borderWidth
        rimStrength: root.borderWidth > 0 ? Theme.glassBorderStrength : 0
        specularStrength: root.highlight ? Theme.glassHighlightStrength : 0
        interactiveLight: root.highlight
        frost: Theme.glassBlur ? (root.backdropItem ? 1 : 0.9) : 0
        sweepOpacity: root.sheen && root.sheenActive && Theme.sheenEnabled ? 0.18 * root.sheenOpacity : 0
        SequentialAnimation on sweep {
            running: lens.visible && lens.sweepOpacity > 0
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
        color: root.surfaceTint
        border.width: root.borderWidth
        border.color: root.edge
        Behavior on border.color {
            enabled: root.animateColor
            ColorAnimation { duration: 180 }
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
