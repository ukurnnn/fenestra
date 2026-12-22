import QtQuick

// Secondary double-click remains an optional dismissal gesture. Observe the
// existing target passively: an opaque, fullscreen MouseArea used to swallow
// every first secondary click on the backdrop and compete with text focus.
Item {
    id: root
    property var target: null

    function dismiss() {
        if (!target) return
        if (target instanceof PopupPanel) target.dismiss()
        else target.visible = false
    }

    TapHandler {
        parent: root.target?.contentItem ?? root.parent
        enabled: !!root.target && root.target.visible
        acceptedButtons: Qt.RightButton
        gesturePolicy: TapHandler.DragThreshold
        onDoubleTapped: root.dismiss()
    }
}
