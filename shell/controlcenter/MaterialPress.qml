pragma ComponentBehavior: Bound
import QtQuick
import ".."

// Most tiles are never pressed. Construct the optional native ripple on its
// first press, keep it through release, then discard it with the hidden page.
Loader {
    id: effect
    required property Rectangle surface
    required property MouseArea input
    required property color ink
    property bool keyboardPress: false
    readonly property bool held: input.containsPress || keyboardPress
    readonly property bool available: Theme.materialMotion && visible && enabled
        && (!Window.window || Window.window.visible)
    property bool armed: false
    anchors.fill: parent
    active: available && (held || armed)
    onHeldChanged: if (held && available) armed = true
    onAvailableChanged: armed = available && held
    source: Qt.resolvedUrl("MaterialWave.qml")
    onLoaded: {
        item.clipRadius = Qt.binding(() => effect.surface.radius)
        item.color = Qt.binding(() => Qt.rgba(effect.ink.r, effect.ink.g, effect.ink.b, 0.12))
        item.anchor = Qt.binding(() => effect.keyboardPress ? null : effect.input)
        item.pressed = Qt.binding(() => effect.held)
    }
}
