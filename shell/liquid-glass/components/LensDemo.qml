pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: scene
    focus: true
    clip: true
    signal dismissed()
    property bool hiddenIcons: false
    property real bend: 1.72
    property real matte: 0.8
    property real phase: 0
    property int paletteIndex: 0
    property real paletteShift: paletteIndex
    property bool playing: false
    property bool joined: false
    property real motion: playing ? 1 : 0
    property real merge: joined ? 1 : 0
    property real press: pointer.pressed ? 1 : 0
    property real light: pointer.containsMouse ? 1 : 0
    property real lightX: pointer.mouseX
    property real lightY: pointer.mouseY
    property real centerX: 0.5
    property real centerY: 0.5
    property int activeButton: -1
    Component.onCompleted: forceActiveFocus()
    readonly property real unitSize: Math.min(width/7.05,height*0.243)
    readonly property real sizeFactor: 1 + press * 0.042

    Behavior on motion { NumberAnimation { duration: 165; easing.type: Easing.InOutQuad } }
    Behavior on paletteShift { NumberAnimation { duration: 720; easing.type: Easing.InOutCubic } }
    Behavior on merge { NumberAnimation { duration: 560; easing.type: Easing.InOutBack; easing.overshoot: 0.85 } }
    Behavior on press { NumberAnimation { duration: 185; easing.type: Easing.OutCubic } }
    Behavior on light { NumberAnimation { duration: 230 } }

    FrameAnimation {
        running: scene.playing && scene.visible
        onTriggered: scene.phase = (scene.phase + Math.min(frameTime,0.05) / 12) % 1
    }
    function activate(index) {
        switch (index) {
        case 0: --paletteIndex; break
        case 1: playing = !playing; break
        case 2: ++paletteIndex; break
        case 3: joined = !joined; break
        }
    }
    Keys.onSpacePressed: activate(1)
    Keys.onLeftPressed: activate(0)
    Keys.onRightPressed: activate(2)
    Keys.onReturnPressed: activate(3)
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

    ShaderEffect {
        id: backdrop
        anchors.fill: parent
        property real aspect: width / Math.max(1, height)
        property real phase: scene.phase
        property real paletteShift: scene.paletteShift
        fragmentShader: Qt.resolvedUrl("../shaders/silk.frag.qsb")
    }
    GlassSource {
        id: glassInput
        anchors.fill: parent
        sourceItem: backdrop
        visible: true
        hideSource: true
        blurRadius: scene.unitSize * 0.072
    }
    LiquidGlass {
        id: lens
        source: glassInput
        height: scene.unitSize * scene.sizeFactor
        width: height*3.04
        x: Math.max(0, Math.min(scene.width-extent, scene.width*scene.centerX - extent/2))
        y: Math.max(0, Math.min(scene.height-height, scene.height*scene.centerY - height/2))
        bubbleDiameter: height
        gap: height*(0.15-0.246*scene.merge)
        fusion: height*(0.21+0.37*scene.merge)
        lightPower: scene.light*(0.68+0.72*scene.press)
        lightPosition: Qt.point(scene.lightX-x,scene.lightY-y)
        interactiveLight: false
        shadow: true
        edgeThickness: 0.315 * height
        refractionStrength: 0.5 * height * (scene.bend + scene.press*0.28)
        frost: scene.matte
        Repeater {
            model: 4
            Glyph {
                required property int index
                kind: index
                opacity: scene.hiddenIcons ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 185 } }
                width: lens.height * (index===3 ? 0.414 : index===1 ? 0.425 : 0.392)
                height: width
                x: (index===3 ? lens.extent-lens.bubbleDiameter*0.5 :
                    lens.width*0.5 + (index-1)*lens.height*0.872) - width * 0.5
                y: (lens.height-height)*0.5
                press: scene.activeButton===index ? scene.press : 0
                playState: scene.motion
                heartState: Math.max(0,Math.min(1,scene.merge))
            }
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        property real startX
        property real startY
        property real originX
        property real originY
        property bool dragged: false
        function buttonAt(mx,my) {
            const x0 = mx-lens.x, dy = my-lens.y-lens.height/2, r = lens.height/2
            const dx = Math.max(0, Math.abs(x0-lens.width/2) - lens.width/2 + r)
            const circleX = x0-lens.extent+r
            if (circleX*circleX+dy*dy <= r*r) return 3
            if (dx*dx+dy*dy > r*r) return -1
            return x0 < lens.width*0.355 ? 0 : (x0 > lens.width*0.645 ? 2 : 1)
        }
        cursorShape: dragged && pressed ? Qt.ClosedHandCursor :
                     buttonAt(mouseX,mouseY)>=0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: mouse => {
            const target = buttonAt(mouse.x,mouse.y)
            if (target<0) { mouse.accepted = false; return }
            scene.activeButton = target
            startX = mouse.x; startY = mouse.y
            originX = scene.centerX; originY = scene.centerY
            dragged = false
        }
        onPositionChanged: mouse => {
            if (!pressed) return
            const dx = mouse.x - startX, dy = mouse.y - startY
            if (dx*dx + dy*dy > 25) dragged = true
            if (!dragged) return
            const mx = scene.unitSize*2.26/width, my = scene.unitSize*0.63/height
            scene.centerX = Math.max(mx,Math.min(1-mx,originX + dx/width))
            scene.centerY = Math.max(my,Math.min(1-my,originY + dy/height))
        }
        onWheel: wheel => {
            const step = wheel.angleDelta.y / 120
            if (wheel.modifiers & Qt.ShiftModifier)
                scene.matte = Math.max(0, Math.min(1, scene.matte + 0.05 * step))
            else
                scene.bend = Math.max(0, Math.min(2.4, scene.bend + 0.08 * step))
            wheel.accepted = true
        }
        onReleased: mouse => {
            if (!dragged) scene.activate(scene.activeButton)
            dragged = false
        }
    }
}
