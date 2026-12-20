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
    property Glass.GlassSource glassSource: null
    // Offset of a popup or an anchored layer within its output, in logical pixels.
    property point screenOffset: Qt.point(0, 0)
    readonly property bool shaderActive: glass && lens.supported
                                          && (base.a > 0 || borderWidth > 0 || highlight)
    default property alias content: contentLayer.data

    // Animate the tint once, regardless of which rendering path is active.
    property color surfaceTint: base
    Behavior on surfaceTint {
        enabled: root.animateColor
        ColorAnimation { duration: 180 }
    }

    // A ShaderEffectSource cannot span Wayland windows. Recreate only the
    // visible part of Silk for this surface and leave hidden panels unloaded.
    Loader {
        id: silk
        active: root.shaderActive && Theme.silkEnabled && !root.glassSource && !root.backdropItem
                && root.visible && root.opacity > 0 && root.width > 0 && root.height > 0
        visible: false
        readonly property point origin: {
            if (!active || !root.parent) return Qt.point(0, 0)
            // Include the moving container of draggable desktop widgets.
            const container = root.parent
            const p = container.parent
                    ? container.parent.mapToItem(null, container.x + root.x, container.y + root.y)
                    : Qt.point(root.x, root.y)
            return Qt.point(Math.round(p.x + root.screenOffset.x), Math.round(p.y + root.screenOffset.y))
        }
        sourceComponent: Glass.GlassSource {
            readonly property int margin: Math.ceil(lens.span * 0.55 + 3)
            sourceItem: Glass.Silk {
                width: Math.max(1, root.Screen.width)
                height: Math.max(1, root.Screen.height)
            }
            sourceRect: {
                const x = Math.max(0, silk.origin.x - margin)
                const y = Math.max(0, silk.origin.y - margin)
                const right = Math.min(root.Screen.width, silk.origin.x + Math.ceil(root.width) + margin)
                const bottom = Math.min(root.Screen.height, silk.origin.y + Math.ceil(root.height) + margin)
                return Qt.rect(x, y, Math.max(1, right - x), Math.max(1, bottom - y))
            }
            blurRadius: lens.span * 0.072
        }
    }

    Glass.LiquidGlass {
        id: lens
        anchors.fill: parent
        visible: root.shaderActive
        source: root.glassSource ?? (silk.item as Glass.GlassSource)
        shadow: !root.notch
        density: Theme.glassOpacity / 0.75
        // Text needs more contrast on bright Silk bands than the large glyphs.
        shade: Theme.silkEnabled && !root.backdropItem ? 0.54 : 0.225
        radius: root.effectiveRadius
        notch: root.notch
        notchFlare: root.notchFlare
        tintColor: root.surfaceTint
        rimColor: root.edge
        innerGlow: root.highlight ? root.innerGlow : "transparent"
        // A modal over transparent QML content must obscure the original text.
        underlay: root.backdropItem ? Theme.bg : "transparent"
        sourceOffset: {
            if (silk.item && lens.capture === silk.item)
                return Qt.point(silk.origin.x - lens.capture.sourceRect.x, silk.origin.y - lens.capture.sourceRect.y)
            const item = lens.capture?.sourceItem
            if (!item || !root.parent) return Qt.point(0, 0)
            return root.parent.mapToItem(item, root.x, root.y)
        }
        rimWidth: root.borderWidth
        rimStrength: root.borderWidth > 0 ? Theme.glassBorderStrength : 0
        specularStrength: root.highlight ? Theme.glassHighlightStrength : 0
        interactiveLight: root.highlight
        frost: Theme.glassBlur ? (root.backdropItem ? 1 : 0.8) : 0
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
