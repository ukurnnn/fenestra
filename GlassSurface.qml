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
    property real edgeWidth: 18           // px: ширина полосы преломления у края
    property real shadowStrength: 0.35    // 0..1: внешняя мягкая тень
    property bool shadowEnabled: true     // бар у края экрана отключает: тени нет места затухнуть
    property int shadowSpread: 36         // px: запас под тень вокруг панели
    property bool darkMode: Theme.isDark

    readonly property bool useLiquid: root.liquidEnabled && Theme.glassEnabled
                                      && !Theme.obsidianActive && Wallpaper.available
    default property alias content: contentLayer.data

    // Позиция панели в экранных координатах — для выравнивания сэмпла обоев.
    property point surfacePos: Qt.point(0, 0)
    function syncSurfacePos() {
        var w = root.QsWindow ? root.QsWindow.window : null
        if (!w) return
        var p = root.mapToItem(null, 0, 0)
        root.surfacePos = Qt.point((w.x || 0) + p.x, (w.y || 0) + p.y)
    }
    onXChanged: syncTimer.restart()
    onYChanged: syncTimer.restart()
    onWidthChanged: syncTimer.restart()
    onHeightChanged: syncTimer.restart()
    onVisibleChanged: syncTimer.restart()
    onUseLiquidChanged: syncTimer.restart()
    onParentChanged: syncTimer.restart()
    Component.onCompleted: syncTimer.restart()
    Timer {
        id: syncTimer
        interval: 60
        onTriggered: root.syncSurfacePos()
    }
    Connections {
        target: root.QsWindow ? root.QsWindow.window : null
        function onVisibleChanged() { syncTimer.restart() }
    }

    // Обои-подложка: сэмплируется шейдером с выравниванием по экрану.
    // Видимый Item, вынесенный за пределы окна (x:-5000): у видимых элементов
    // scene graph гарантированно создаёт текстуру; за границами surface
    // композитор её не рисует.
    Image {
        id: wallpaperSource
        x: -5000
        width: Screen.width
        height: Screen.height
        source: Wallpaper.urlFor(Screen.name)
        sourceSize: Qt.size(Screen.width, Screen.height)
        fillMode: Image.Stretch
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

    // Liquid Glass: SDF-скругление, преломление обоев, направленный блик,
    // внутреннее свечение и внешняя тень — одним шейдером. Фон берётся из
    // копии обоев, выровненной по экранным координатам панели.
    // Без тени эффект ровно по размеру панели — без лишней перерисовки.
    ShaderEffect {
        id: liquidFx
        anchors.fill: parent
        anchors.margins: -(root.shadowEnabled ? root.shadowSpread : 0)
        visible: root.useLiquid
        z: 2

        property var uWallpaper: wallpaperSource
        property vector4d uGeom: Qt.vector4d(root.width, root.height, root.surfacePos.x, root.surfacePos.y)
        property vector4d uWall: Qt.vector4d(Screen.width, Screen.height, root.shadowEnabled ? root.shadowSpread : 0, 0)
        property vector4d uLook: Qt.vector4d(root.effectiveRadius, root.edgeWidth,
                                             root.refraction * root.edgeWidth, root.blurRadius)
        property vector4d uLight: Qt.vector4d(root.specular, root.glassStrength, 1.0,
                                              (root.elevated && root.shadowEnabled ? root.shadowStrength : 0) * (root.darkMode ? 1.25 : 1.0))
        property vector4d uGrade: Qt.vector4d(root.darkMode ? 0.045 : 0.06, 1.3, 0.02, 0)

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
        visible: !root.useLiquid || liquidFx.status === ShaderEffect.Error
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
        visible: !root.useLiquid && root.highlight && Theme.glassEnabled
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
