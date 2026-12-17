import QtQuick

Item {
    id: root

    // Основные настройки материала
    property Item backdropItem: null
    property real radius: 22
    property color tintColor: Qt.rgba(1.0, 1.0, 1.0, 0.14)
    property real edgeThickness: 20.0
    property real refractionStrength: 20.0
    property real chromaticAberration: 0.24
    property real blurRadius: 8.5
    property real specularStrength: 0.90
    property bool interactiveLight: true

    default property alias contentData: contentContainer.data

    // Внутреннее состояние для плавного слежения света за курсором
    property real _targetMouseX: width * 0.25
    property real _targetMouseY: height * 0.25
    property real _smoothMouseX: _targetMouseX
    property real _smoothMouseY: _targetMouseY
    property real _mouseIntensity: hoverHandler.hovered ? 1.0 : 0.0

    Behavior on _smoothMouseX { SmoothedAnimation { velocity: 1400 } }
    Behavior on _smoothMouseY { SmoothedAnimation { velocity: 1400 } }
    Behavior on _mouseIntensity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    // Пустой 2x2 источник, чтобы sampler2D всегда был валиден в режиме без backdropItem
    Rectangle {
        id: fallbackBackdrop
        width: 2
        height: 2
        color: "transparent"
        opacity: 0.0
    }

    // Захват области фона строго под текущим виджетом
    ShaderEffectSource {
        id: backdropCapture
        anchors.fill: parent
        visible: false
        live: true
        smooth: true
        sourceItem: root.backdropItem !== null ? root.backdropItem : fallbackBackdrop
        sourceRect: {
            if (!root.backdropItem) return Qt.rect(0, 0, 2, 2);
            // Читаем геометрию явно, чтобы привязка обновлялась при перемещении/анимациях
            const _rx = root.x;
            const _ry = root.y;
            const _rw = root.width;
            const _rh = root.height;
            const pt = root.mapToItem(root.backdropItem, 0, 0);
            return Qt.rect(pt.x, pt.y, Math.max(1, _rw), Math.max(1, _rh));
        }
    }

    // Стеклянный шейдер
    ShaderEffect {
        id: shader
        anchors.fill: parent

        property var source: backdropCapture
        property color tintColor: root.tintColor
        property size itemSize: Qt.size(Math.max(2, width), Math.max(2, height))
        property point mousePos: Qt.point(root._smoothMouseX, root._smoothMouseY)
        property real cornerRadius: root.radius
        property real edgeThickness: root.edgeThickness
        property real refractionStrength: root.refractionStrength
        property real chromaticAberration: root.chromaticAberration
        property real blurRadius: root.blurRadius
        property real specularStrength: root.specularStrength
        property real mouseStrength: root._mouseIntensity
        property real hasSource: root.backdropItem !== null ? 1.0 : 0.0

        fragmentShader: Qt.resolvedUrl("../shaders/liquidglass.frag.qsb")
    }

    // Пассивное отслеживание курсора без перехвата кликов
    HoverHandler {
        id: hoverHandler
        enabled: root.interactiveLight
        onPointChanged: {
            root._targetMouseX = point.position.x;
            root._targetMouseY = point.position.y;
        }
    }

    // Контейнер для дочерних элементов
    Item {
        id: contentContainer
        anchors.fill: parent
    }
}
