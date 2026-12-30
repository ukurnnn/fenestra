pragma ComponentBehavior: Bound
import QtQuick

// A release can be lost when an output disappears and the compositor
// reconfigures Settings. Never submit the old grab to the new inspector.
CCSlider {
    id: slider
    required property var output
    required property real configuredValue
    property bool commitOnRelease: false
    property bool cancelled: false
    signal edited(real nextValue)
    signal previewed(real nextValue)

    value: configuredValue
    onOutputChanged: {
        if (!pressed) return
        cancelled = true
        pressed = false
        // Both profiles may have had the same stored value before the drag.
        value = Qt.binding(() => slider.configuredValue)
    }
    onPressedChanged: {
        if (pressed) cancelled = false
        else if (commitOnRelease && !cancelled) edited(value)
    }
    onMoved: {
        if (cancelled) value = Qt.binding(() => slider.configuredValue)
        else if (pressed && commitOnRelease) previewed(value)
        else edited(value)
    }
    onStepped: nextValue => edited(nextValue)
}
