import QtQuick

Transport {
    id: scene
    demo: true
    focus: true
    signal dismissed()
    property int paletteIndex: 0
    paletteShift: paletteIndex
    Behavior on paletteShift { NumberAnimation { duration: 720; easing.type: Easing.InOutCubic } }
    Component.onCompleted: forceActiveFocus()

    FrameAnimation {
        running: scene.playing && scene.visible
        onTriggered: scene.phase = (scene.phase + Math.min(frameTime,0.05) / 12) % 1
    }
    onActivated: index => {
        switch (index) {
        case 0: --paletteIndex; break
        case 1: playing = !playing; break
        case 2: ++paletteIndex; break
        case 3: joined = !joined; break
        }
    }
    Keys.onSpacePressed: activated(1)
    Keys.onLeftPressed: activated(0)
    Keys.onRightPressed: activated(2)
    Keys.onReturnPressed: activated(3)
    Keys.onEscapePressed: scene.dismissed()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_H) {
            hiddenIcons = !hiddenIcons
            event.accepted = true
        } else if (event.key === Qt.Key_R) {
            centerX = 0.5; centerY = 0.5
            playing = false; joined = false; phase = 0; paletteIndex = 0
            bend = 1.72; matte = 0.8; hiddenIcons = false
            event.accepted = true
        }
    }
}
