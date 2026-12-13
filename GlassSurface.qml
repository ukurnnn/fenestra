import QtQuick
import Quickshell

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
    property bool elevated: true
    property bool highlight: true

    property bool sheen: false
    property bool sheenActive: true
    property int sheenDuration: 8000
    property int sheenPause: 4500
    property real sheenOpacity: 0.28

    // Bar islands opt out; panels/popups opt in to keep the theme color fades.
    property bool animateColor: false

    // === Liquid Glass (шейдерная ветка) ===
    // Включается для стиля «glass»: прозрачное стекло без цветной тонировки,
    // преломление и блики рисует шейдер, размытие фона делает композитор.
    // Имя не "enabled": Item.enabled занят обработкой ввода.
    property bool liquidEnabled: Theme.glassEnabledSetting
    property real glassStrength: 0.9      // 0..1: сила преломления и бликов
    property real blurRadius: 16 * Theme.glassBlurStrength // px: лёгкое размытие сэмпла обоев
    property real refraction: Theme.glassRefraction // 0..1: сила загиба фона через край
    property real specular: Math.min(1.2, Theme.glassHighlightStrength) // 0..1.2: яркость кромки и блика
    property real edgeWidth: Theme.glassEdgeWidth // px: ширина полосы преломления у края
    property real shadowStrength: 0.35    // 0..1: внешняя мягкая тень
    property bool shadowEnabled: true     // бар у края экрана отключает: тени нет места затухнуть
    property int shadowSpread: 36         // px: запас под тень вокруг панели
    property bool darkMode: Theme.isDark

    readonly property bool useLiquid: root.liquidEnabled && Theme.glassEnabled
                                      && !Theme.obsidianActive && Wallpaper.available
    // Слой-копия обоев (liquidFx) рисует обои, а не то, что реально под панелью:
    // он корректен только в режиме xray композитора. По умолчанию (Преломление
    // = 0) не рисуется вообще — стекло показывается через композитный blur
    // (non-xray) поверх полупрозрачной подложки baseLayer.
    readonly property bool wallpaperFxActive: root.useLiquid && root.refraction > 0
    default property alias content: contentLayer.data

    // Позиция панели для шейдера НЕ нужна: вершинный шейдер считает экранную
    // позицию из qt_Matrix per-draw — нулевой лаг при любых анимациях,
    // включая scale и Translate, которые не меняют x/y.

    // === Позиция окна на мониторе ===
    // Шейдер считает monitor-px из qt_Matrix, но viewport — это ОКНО, а не
    // монитор: бар 1920x52 в (0,0), ЦУ/док 1920x(экран−48) в (0,48) из-за
    // эксклюзивной зоны бара, попапы — маленькие PopupWindow. QsWindow не
    // отдаёт позицию (w.x = NaN), поэтому восстанавливаем её из якорей.
    function windowOriginOf(w) {
        if (!w) return Qt.point(0, 0)
        var m = w.margins ? w.margins : null
        var ml = m ? (m.left || 0) : 0
        var mt = m ? (m.top || 0) : 0
        var mr = m ? (m.right || 0) : 0
        var mb = m ? (m.bottom || 0) : 0
        var a = w.anchors
        var x = 0
        var y = 0
        if (a) {
            if (a.left) x = ml
            else if (a.right) x = Screen.width - w.width - mr
            if (a.top && a.bottom) y = Screen.height - w.height - mb
            else if (a.top) y = mt
            else if (a.bottom) y = Screen.height - w.height - mb
        }
        return Qt.point(x, y)
    }
    readonly property point winOrigin: {
        var w = root.QsWindow ? root.QsWindow.window : null
        if (!w) return Qt.point(0, 0)
        // PopupWindow: якорится к родительскому окну через anchor.rect.
        if (w.anchor !== undefined && w.anchor !== null && w.anchor.window) {
            var po = root.windowOriginOf(w.anchor.window)
            return Qt.point(po.x + (w.anchor.rect.x || 0), po.y + (w.anchor.rect.y || 0))
        }
        return root.windowOriginOf(w)
    }
    readonly property size winSize: {
        var w = root.QsWindow ? root.QsWindow.window : null
        return w ? Qt.size(w.width, w.height) : Qt.size(0, 0)
    }

    // Обои-подложка: сэмплируется шейдером с выравниванием по экрану.
    // Видимый Item, вынесенный за пределы окна (x:-5000): у видимых элементов
    // scene graph гарантированно создаёт текстуру; за границами surface
    // композитор её не рисует. PreserveAspectCrop: обои больше экрана
    // (например 4096x2160 на 1920x1080), демон рендерит их с обрезкой по
    // краям — Stretch сжимал картинку и давал швы со стеклом.
    Image {
        id: wallpaperSource
        x: -5000
        width: Screen.width
        height: Screen.height
        source: Wallpaper.urlFor(Screen.name)
        sourceSize: Qt.size(Screen.width, Screen.height)
        fillMode: Image.PreserveAspectCrop
        cache: true
        asynchronous: false
        visible: true
    }

    // 1. Depth shadow. Sits behind the translucent base and peeks out below it.
    Rectangle {
        id: softShadowLayer
        x: 0
        y: 3
        width: parent.width
        height: parent.height
        radius: root.effectiveRadius + 2
        color: Qt.rgba(0, 0, 0, Theme.glassDepthShadow.a * 0.5)
        visible: !root.useLiquid && root.shadowEnabled && root.elevated && Theme.glassEnabled
        z: 0
    }

    Rectangle {
        id: shadowLayer
        x: 0
        y: 8
        width: parent.width
        height: parent.height
        radius: root.effectiveRadius + 2
        color: Theme.glassDepthShadow
        visible: !root.useLiquid && root.shadowEnabled && root.elevated && Theme.glassEnabled
        z: 1
    }

    // Liquid Glass: два прохода одним шейдером.
    // 1) Рефракция — ровно по размеру панели, БЕЗ запаса наружу: за пределами
    //    скруглённой формы альфа строго 0, ничего не торчит за края.
    // 2) Тень — отдельный проход (uGrade.w=1) с запасом shadowSpread вокруг,
    //    сэмплы обоев не берёт. Бар отключает тень целиком (shadowEnabled:
    //    false): её некуда затухнуть в узком окне.
    ShaderEffect {
        id: liquidFx
        anchors.fill: parent
        visible: root.wallpaperFxActive
        z: 2

        property var uWallpaper: wallpaperSource
        property vector4d uGeom: Qt.vector4d(root.width, root.height, 0, 0)
        property vector4d uWall: Qt.vector4d(Screen.width, Screen.height,
                                             root.edgeWidth, root.refraction * 24.0)
        property vector4d uLook: Qt.vector4d(root.effectiveRadius, root.blurRadius,
                                             root.specular, Theme.glassAberration)
        property vector4d uLight: Qt.vector4d(root.glassStrength, 0, 0, 0)
        property vector4d uGrade: Qt.vector4d(root.darkMode ? 0.045 : 0.06, 1.3, 0.02, 0)
        property vector4d uWin: Qt.vector4d(root.winSize.width, root.winSize.height,
                                            root.winOrigin.x, root.winOrigin.y)

        vertexShader: "shaders/LiquidGlass.vert.qsb"
        fragmentShader: "shaders/LiquidGlass.frag.qsb"
    }

    // Внешняя мягкая тень — отдельный проход того же шейдера.
    ShaderEffect {
        id: shadowFx
        anchors.fill: parent
        anchors.margins: -root.shadowSpread
        visible: root.useLiquid && root.shadowEnabled && root.elevated && root.shadowStrength > 0
        z: 1

        property var uWallpaper: wallpaperSource
        property vector4d uGeom: Qt.vector4d(root.width, root.height, root.shadowSpread, 0)
        property vector4d uWall: Qt.vector4d(Screen.width, Screen.height, root.edgeWidth, 0)
        property vector4d uLook: Qt.vector4d(root.effectiveRadius, 0, 0, 0)
        property vector4d uLight: Qt.vector4d(0, root.shadowStrength * (root.darkMode ? 1.25 : 1.0), 0, 0)
        property vector4d uGrade: Qt.vector4d(0, 0, 0, 1)
        property vector4d uWin: liquidFx.uWin

        vertexShader: "shaders/LiquidGlass.vert.qsb"
        fragmentShader: "shaders/LiquidGlass.frag.qsb"
    }

    // 2. Glass base and edge (fallback / obsidian).
    Rectangle {
        id: baseLayer
        anchors.fill: parent
        radius: root.effectiveRadius
        color: root.base
        border.color: root.edge
        border.width: root.borderWidth
        visible: !root.wallpaperFxActive || liquidFx.status === ShaderEffect.Error
        z: 3

        Behavior on color {
            enabled: root.animateColor
            ColorAnimation { duration: 180 }
        }
        Behavior on border.color {
            enabled: root.animateColor
            ColorAnimation { duration: 180 }
        }
    }

    // 3. Soft top highlight fading into the panel. Keep the rectangle at full
    // surface height so its radius is not clamped by a short band; the gradient
    // makes only the top 20% visible and keeps the glow inside the base corners.
    Rectangle {
        anchors.fill: parent
        anchors.margins: Math.min(1, root.borderWidth)
        radius: Math.max(0, root.effectiveRadius - 1)
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.innerGlow }
            GradientStop { position: 0.16; color: "transparent" }
            GradientStop { position: 1.0; color: "transparent" }
        }
        visible: !root.wallpaperFxActive && root.highlight && Theme.glassEnabled
        z: 4
    }

    // 4. Clipped diagonal sheen sweep.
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

    // 5. Consumer content, always above the decorative layers.
    Item {
        id: contentLayer
        anchors.fill: parent
        z: 7
    }
}
