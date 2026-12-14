import QtQuick
import QtQuick.Shapes
import Quickshell

// Стеклянная поверхность без чтения фона: композитный blur делает niri
// (background-effect), а здесь рисуются только слои поверх него —
// нейтральная заливка, направленная кромка, верхний блик и свечение.
// Никаких копий обоев и ShaderEffect: стекло не зависит от того, что под ним.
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

    property bool sheen: false
    property bool sheenActive: true
    property int sheenDuration: 8000
    property int sheenPause: 4500
    property real sheenOpacity: 0.28

    // Bar islands opt out; panels/popups opt in to keep the theme color fades.
    property bool animateColor: false

    // Стекло включается стилем темы; classic/obsidian остаются сплошными.
    readonly property bool glass: Theme.glassEnabled && !Theme.obsidianActive

    default property alias content: contentLayer.data

    // Контур скруглённого прямоугольника для PathSvg.
    function roundedRectPath(x, y, w, h, r) {
        if (w <= 0 || h <= 0) return ""
        r = Math.max(0, Math.min(r, Math.min(w, h) / 2))
        return "M " + (x + r) + " " + y +
               " H " + (x + w - r) +
               " A " + r + " " + r + " 0 0 1 " + (x + w) + " " + (y + r) +
               " V " + (y + h - r) +
               " A " + r + " " + r + " 0 0 1 " + (x + w - r) + " " + (y + h) +
               " H " + (x + r) +
               " A " + r + " " + r + " 0 0 1 " + x + " " + (y + h - r) +
               " V " + (y + r) +
               " A " + r + " " + r + " 0 0 1 " + (x + r) + " " + y + " Z"
    }

    // Кольцо шириной 1–1.5 px: внешний контур + внутренний вырез.
    // Заливка odd-even, поэтому кромка повторяет скругление целиком.
    function rimPath() {
        var w = root.width
        var h = root.height
        if (w <= 0 || h <= 0) return ""
        var r = root.effectiveRadius
        var bw = Math.max(1.0, Math.min(1.5, root.borderWidth))
        var inset = 0.5
        var outer = roundedRectPath(inset, inset, w - 2 * inset, h - 2 * inset, r)
        var inner = roundedRectPath(inset + bw, inset + bw,
                                    w - 2 * (inset + bw), h - 2 * (inset + bw),
                                    Math.max(0, r - bw))
        return outer + " " + inner
    }

    // 1. Нейтральная заливка 4–8% без цветности (Theme.glassPanel).
    Rectangle {
        id: baseLayer
        anchors.fill: parent
        radius: root.effectiveRadius
        color: root.base
        border.width: root.glass ? 0 : root.borderWidth
        border.color: root.edge
        z: 1

        Behavior on color {
            enabled: root.animateColor
            ColorAnimation { duration: 180 }
        }
        Behavior on border.color {
            enabled: root.animateColor
            ColorAnimation { duration: 180 }
        }
    }

    // 2. Кромка по всему контуру: светлая с верхне-левого края, гаснет,
    //    снизу-справа тонкая тёмная. Градиент заливки кольца не сэмплирует
    //    фон — работает одинаково на светлом и тёмном.
    Shape {
        id: rim
        anchors.fill: parent
        visible: root.glass && root.borderWidth > 0
        z: 2

        ShapePath {
            fillRule: ShapePath.OddEvenFill
            strokeWidth: 0
            fillGradient: LinearGradient {
                x1: 0
                y1: 0
                x2: rim.width
                y2: rim.height
                GradientStop { position: 0.0; color: Theme.glassLine(0.55) }
                GradientStop { position: 0.42; color: Theme.glassLine(0.10) }
                GradientStop { position: 0.62; color: Theme.glassDarkLine(0.10) }
                GradientStop { position: 1.0; color: Theme.glassDarkLine(0.45) }
            }
            PathSvg { path: root.rimPath() }
        }
    }

    // 3. Внутреннее свечение у края: 1–2% белого на 12–20 px вниз.
    Rectangle {
        anchors.fill: parent
        anchors.margins: Math.min(1, root.borderWidth)
        radius: Math.max(0, root.effectiveRadius - 1)
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.innerGlow }
            GradientStop { position: Math.min(0.5, 18 / Math.max(1, root.height)); color: "transparent" }
            GradientStop { position: 1.0; color: "transparent" }
        }
        visible: root.glass && root.highlight
        z: 3
    }

    // 4. Короткая дуга-блик вдоль верхнего края.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.max(1, root.borderWidth)
        width: Math.min(parent.width * 0.45, 260)
        height: 2
        radius: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: Theme.glassHighlight }
            GradientStop { position: 1.0; color: "transparent" }
        }
        opacity: root.highlight ? 1 : 0
        visible: root.glass && root.highlight
        z: 4
    }

    // 5. Clipped diagonal sheen sweep.
    Item {
        id: sheenLayer
        anchors.fill: parent
        anchors.margins: Math.min(1, root.borderWidth)
        clip: true
        visible: root.sheen && Theme.glassEnabled && Theme.sheenEnabled
        z: 6

        Rectangle {
            id: sheenBand
            width: parent.width * 0.14
            height: parent.height * 1.4
            y: -parent.height * 0.2
            rotation: 16
            radius: width / 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: Theme.glassHighlightSoft }
                GradientStop { position: 1.0; color: "transparent" }
            }
            opacity: root.sheenOpacity

            SequentialAnimation on x {
                running: root.sheenActive && sheenLayer.visible
                loops: Animation.Infinite
                NumberAnimation {
                    from: -sheenBand.width * 1.5
                    to: sheenLayer.width + sheenBand.width
                    duration: root.sheenDuration
                    easing.type: Easing.InOutSine
                }
                PauseAnimation { duration: root.sheenPause }
            }
        }
    }

    // 6. Consumer content, always above the decorative layers.
    Item {
        id: contentLayer
        anchors.fill: parent
        z: 7
    }
}
