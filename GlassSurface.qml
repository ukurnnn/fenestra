import QtQuick
import QtQuick.Shapes
import Quickshell

// Стеклянная поверхность: нейтральные слои (заливка, кромка, верхний блик,
// свечение) плюс оверлей шейдера — блики SDF-фаски и свет за курсором.
// Реальный фон под поверхностью размывает niri (background-effect), поэтому
// стекло нативно следует за сменой обоев и рабочих столов.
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
    readonly property bool shaderActive: root.glass && liquidFx.status !== ShaderEffect.Error
                                       && (root.base.a > 0 || root.borderWidth > 0 || root.highlight)

    // Блик за курсором: обновляется только по событиям мыши.
    property real _pointerX: root.width * 0.5
    property real _pointerY: root.height * 0.5
    property real _pointerOpacity: 0
    Behavior on _pointerX { enabled: root.shaderActive; SmoothedAnimation { velocity: 1400 } }
    Behavior on _pointerY { enabled: root.shaderActive; SmoothedAnimation { velocity: 1400 } }
    Behavior on _pointerOpacity {
        enabled: root.shaderActive
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }
    HoverHandler {
        id: pointerHover
        enabled: root.shaderActive
        onPointChanged: {
            if (root.shaderActive && hovered && point) {
                root._pointerX = point.position.x
                root._pointerY = point.position.y
            }
        }
        onHoveredChanged: {
            root._pointerOpacity = hovered ? 1.0 : 0.0
            if (hovered && point) {
                root._pointerX = point.position.x
                root._pointerY = point.position.y
            }
        }
    }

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

    // Открытый контур капли без верхней кромки — для обводки.
    function dropletOutlinePath(w, h, flare, r) {
        w = w === undefined ? root.width : w
        h = h === undefined ? root.height : h
        if (w <= 0 || h <= 0) return ""
        var f = Math.max(0, Math.min(flare === undefined ? root.notchFlare : flare,
                                    Math.min(w / 4, h / 2)))
        var rr = Math.max(0, Math.min(r === undefined ? root.effectiveRadius : r,
                                     Math.min(w / 2 - f, h / 2)))
        return "M 0 0" +
               " A " + f + " " + f + " 0 0 1 " + f + " " + f +
               " V " + (h - rr) +
               " A " + rr + " " + rr + " 0 0 0 " + (f + rr) + " " + h +
               " H " + (w - f - rr) +
               " A " + rr + " " + rr + " 0 0 0 " + (w - f) + " " + (h - rr) +
               " V " + f +
               " A " + f + " " + f + " 0 0 1 " + w + " 0"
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

    // Liquid Glass: SDF-фаска с бликами и светом за курсором поверх blur niri.
    ShaderEffect {
        id: liquidFx
        anchors.fill: parent
        visible: root.shaderActive
        z: 5

        property size itemSize: Qt.size(Math.max(2, root.width), Math.max(2, root.height))
        property point mousePos: Qt.point(root._pointerX, root._pointerY)
        property real cornerRadius: root.effectiveRadius
        property real edgeThickness: Math.max(2, Math.min(20, Math.min(root.width, root.height) * 0.45))
        property real specularStrength: Theme.glassHighlightStrength * (0.35 + 0.65 * Theme.glassBorderStrength)
        property real mouseStrength: root._pointerOpacity
        property real notchMode: root.notch ? 1.0 : 0.0
        property real notchFlare: root.notch ? root.notchFlare : 0.0

        fragmentShader: Qt.resolvedUrl("shaders/liquidglass.frag.qsb")
    }

    // 1. Нейтральная заливка 4–8% без цветности (Theme.glassPanel).
    Rectangle {
        id: baseLayer
        anchors.fill: parent
        visible: !root.notch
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

    // Заливка капли-чёлки.
    Shape {
        id: notchBase
        anchors.fill: parent
        visible: root.notch
        z: 1

        ShapePath {
            fillColor: root.base
            strokeColor: root.edge
            strokeWidth: root.glass ? 0 : root.borderWidth
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.notch ? root.dropletPath() : "" }
        }
    }

    // 2. Кромка по всему контуру: светлая с верхне-левого края, гаснет,
    //    снизу-справа тонкая тёмная. Градиент заливки кольца не сэмплирует
    //    фон — работает одинаково на светлом и тёмном.
    Shape {
        id: rim
        anchors.fill: parent
        visible: root.glass && root.borderWidth > 0 && !root.notch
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

    // Кромка капли-чёлки: только боковины и низ, без линии по верхнему краю.
    Shape {
        id: rimNotch
        anchors.fill: parent
        visible: root.glass && root.notch && root.borderWidth > 0
        z: 2

        ShapePath {
            fillColor: "transparent"
            strokeColor: Theme.glassEdge
            strokeWidth: Math.max(1, Math.min(1.5, root.borderWidth))
            capStyle: ShapePath.FlatCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.notch ? root.dropletOutlinePath() : "" }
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
        visible: root.glass && root.highlight && !root.notch
        z: 3
    }

    // Внутреннее свечение капли-чёлки.
    Shape {
        id: notchGlow
        anchors.fill: parent
        visible: root.glass && root.notch && root.highlight
        z: 3

        ShapePath {
            fillGradient: LinearGradient {
                x1: 0
                y1: 0
                x2: 0
                y2: notchGlow.height
                GradientStop { position: 0.0; color: root.innerGlow }
                GradientStop { position: Math.min(0.5, 18 / Math.max(1, root.height)); color: "transparent" }
                GradientStop { position: 1.0; color: "transparent" }
            }
            PathSvg { path: root.notch ? root.dropletPath() : "" }
        }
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
        visible: root.glass && root.highlight && !root.notch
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
