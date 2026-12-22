pragma ComponentBehavior: Bound
import QtQuick
import ".."

// Resolve Qt's optional Material implementation only on visible Material controls.
Loader {
    id: effect
    required property Rectangle surface
    required property MouseArea input
    required property color ink
    anchors.fill: parent
    active: Theme.materialMotion && visible && enabled
    source: Qt.resolvedUrl("MaterialWave.qml")
    onLoaded: {
        item.clipRadius = Qt.binding(() => effect.surface.radius)
        item.color = Qt.binding(() => Qt.rgba(effect.ink.r, effect.ink.g, effect.ink.b, 0.12))
        item.anchor = effect.input
        item.pressed = Qt.binding(() => effect.input.pressed)
    }
}
