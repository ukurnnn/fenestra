import QtQuick

// Один захват и два прохода размытия на все панели, использующие этот источник.
// sourceItem не должен содержать само стекло.
ShaderEffectSource {
    id: capture
    visible: false
    live: true
    smooth: true
    property real blurRadius: 9
    readonly property alias blurred: vertical
    readonly property real stepSize: Math.max(0, blurRadius) / 2.95
    readonly property real reduction: Math.max(1, stepSize)
    readonly property real w: Math.max(1, sourceRect.width > 0 ? sourceRect.width : (sourceItem?.width ?? 1))
    readonly property real h: Math.max(1, sourceRect.height > 0 ? sourceRect.height : (sourceItem?.height ?? 1))
    readonly property size reduced: Qt.size(Math.max(1, Math.ceil(w / reduction)),
                                           Math.max(1, Math.ceil(h / reduction)))
    ShaderEffectSource {
        id: horizontal
        visible: false
        smooth: true
        hideSource: true
        textureSize: capture.reduced
        sourceItem: ShaderEffect {
            width: capture.reduced.width
            height: capture.reduced.height
            property var src: capture
            property vector2d delta: Qt.vector2d(capture.stepSize / capture.w, 0)
            fragmentShader: Qt.resolvedUrl("../shaders/blur.frag.qsb")
        }
    }
    ShaderEffectSource {
        id: vertical
        visible: false
        smooth: true
        hideSource: true
        textureSize: capture.reduced
        sourceItem: ShaderEffect {
            width: capture.reduced.width
            height: capture.reduced.height
            property var src: horizontal
            property vector2d delta: Qt.vector2d(0, capture.stepSize / capture.h)
            fragmentShader: Qt.resolvedUrl("../shaders/blur.frag.qsb")
        }
    }
}
