import QtQuick

// Static unless explicitly animated by the preview.
ShaderEffect {
    property real aspect: width / Math.max(1, height)
    property real phase: 0
    property real paletteShift: 0
    fragmentShader: Qt.resolvedUrl("../shaders/silk.frag.qsb")
}
