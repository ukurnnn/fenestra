import QtQuick
import QtQuick.Shapes
import Quickshell

// Стеклянная поверхность: слой Liquid Glass (шейдер SDF-линзы) плюс
// запасной вариант из нейтральных слоёв — заливка, кромка, верхний блик
// и свечение — для classic/obsidian и на случай ошибки шейдера.
// Панели и попапы поверх blur niri используют оверлейный режим шейдера;
// бар дополнительно включает линзу с преломлением копии обоев.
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

    // Liquid Glass. Линза (lens) сэмплирует копию обоев и рисует преломление,
    // аберрацию и блики целиком; включается только на баре, под которым нет
    // окон (exclusiveZone). Панели и попапы работают в режиме оверлея:
    // реальный фон размывает niri, шейдер добавляет блики и свет за курсором.
    property bool lens: false
    property Item backdropItem: null

    // Стекло включается стилем темы; classic/obsidian остаются сплошными.
    readonly property bool glass: Theme.glassEnabled && !Theme.obsidianActive
    readonly property bool shaderActive: root.glass && liquidFx.status !== ShaderEffect.Error
                                       && (root.lens || root.base.a > 0 || root.borderWidth > 0 || root.highlight)
    readonly property bool lensActive: root.shaderActive && root.lens
                                       && root.backdropItem !== null
                                       && root.backdropItem.status === Image.Ready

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

    // Пустая текстура для режима оверлея (когда линза не активна).
    Rectangle {
        id: fallbackBackdrop
        x: -2
        y: -2
        width: 2
        height: 2
        color: "transparent"
    }

    // Копия фона под поверхностью (бар передаёт обои экрана).
    ShaderEffectSource {
        id: backdropCapture
        anchors.fill: parent
        visible: false
        live: false
        smooth: true
        hideSource: false
        sourceItem: root.lensActive ? root.backdropItem : fallbackBackdrop
        onSourceItemChanged: if (root.lensActive) scheduleUpdate()
        onSourceRectChanged: if (root.lensActive) scheduleUpdate()
        sourceRect: {
            // Явные чтения геометрии: mapToItem сам не создаёт зависимостей
            // биндинга, а поверхности двигаются и анимируются.
            var _x = root.x
            var _y = root.y
            var _w = root.width
            var _h = root.height
            if (!root.lensActive || !root.backdropItem || _w <= 0 || _h <= 0)
                return Qt.rect(0, 0, 2, 2)
            var p = root.mapToItem(root.backdropItem, 0, 0)
            return Qt.rect(p.x, p.y, Math.max(1, _w), Math.max(1, _h))
        }
    }

    // Liquid Glass: SDF-линза с преломлением/аберрацией/бликами.
    ShaderEffect {
        id: liquidFx
        anchors.fill: parent
        visible: root.shaderActive
        z: 5

        property var wallpaper: backdropCapture
        property color tintColor: root.lensActive ? Theme.glassLensTint : Qt.rgba(0, 0, 0, 0)
        property size itemSize: Qt.size(Math.max(2, root.width), Math.max(2, root.height))
        property point mousePos: Qt.point(root._pointerX, root._pointerY)
        property real cornerRadius: root.effectiveRadius
        property real edgeThickness: Math.max(2, Math.min(20, Math.min(root.width, root.height) * 0.45))
        property real refractionStrength: Theme.glassRefraction * 26.0
        property real chromaticAberration: Theme.glassAberration
        property real blurRadius: Theme.glassBlur ? 8.5 : 0.0
        property real specularStrength: Theme.glassHighlightStrength * (0.35 + 0.65 * Theme.glassBorderStrength)
        property real mouseStrength: root._pointerOpacity
        property real hasSource: root.lensActive ? 1.0 : 0.0

        fragmentShader: Qt.resolvedUrl("shaders/liquidglass.frag.qsb")
    }

    // 1. Нейтральная заливка 4–8% без цветности (Theme.glassPanel).
    Rectangle {
        id: baseLayer
        anchors.fill: parent
        visible: !root.lensActive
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
        visible: root.glass && root.borderWidth > 0 && !root.lensActive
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
        visible: root.glass && root.highlight && !root.lensActive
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
        visible: root.glass && root.highlight && !root.lensActive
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
