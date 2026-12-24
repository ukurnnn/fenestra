pragma ComponentBehavior: Bound
import QtQuick
import ".."

// Native Material Ripple's timing is fixed. Paint a single rounded-clipped
// wave only while a press is active; profile changes control its finite travel.
Item {
    id: wave
    property real clipRadius: 0
    property color color: "transparent"
    property MouseArea anchor: null
    property bool pressed: false
    property real expansion: 0
    property real strength: 0
    property real originX: width / 2
    property real originY: height / 2
    readonly property real reach: Math.sqrt(Math.pow(Math.max(originX, width - originX), 2)
        + Math.pow(Math.max(originY, height - originY), 2))
    readonly property int expansionDuration: Theme.motionDuration(260)
    readonly property int releaseDuration: Theme.motionDuration(180)
    signal finished()

    function startExpansion() {
        expand.stop()
        expand.from = expansion
        expand.to = 1
        expand.duration = Math.max(1, Math.round(expansionDuration * Math.max(0, 1 - expansion)))
        expand.start()
    }
    function startFade() {
        fade.stop()
        if (strength <= 0) { finished(); return }
        fade.from = strength
        fade.to = 0
        fade.duration = Math.max(1, Math.round(releaseDuration * strength))
        fade.start()
    }
    onPressedChanged: {
        if (pressed) {
            fade.stop()
            originX = anchor ? Math.max(0, Math.min(width, anchor.mouseX)) : width / 2
            originY = anchor ? Math.max(0, Math.min(height, anchor.mouseY)) : height / 2
            expansion = 0
            strength = 1
            startExpansion()
        } else {
            startFade()
        }
    }
    onExpansionDurationChanged: if (expand.running) startExpansion()
    onReleaseDurationChanged: if (fade.running) startFade()
    onExpansionChanged: canvas.requestPaint()
    onStrengthChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()
    onClipRadiusChanged: canvas.requestPaint()
    onOriginXChanged: canvas.requestPaint()
    onOriginYChanged: canvas.requestPaint()

    NumberAnimation {
        id: expand
        target: wave
        property: "expansion"
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: fade
        target: wave
        property: "strength"
        easing.type: Easing.OutQuad
        onFinished: {
            expand.stop()
            wave.finished()
        }
    }
    Canvas {
        id: canvas
        anchors.fill: parent
        renderTarget: Canvas.Image
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            if (wave.strength <= 0 || wave.expansion <= 0) return
            const r = Math.max(0, Math.min(wave.clipRadius, width / 2, height / 2))
            ctx.save()
            ctx.beginPath()
            ctx.moveTo(r, 0)
            ctx.lineTo(width - r, 0)
            ctx.quadraticCurveTo(width, 0, width, r)
            ctx.lineTo(width, height - r)
            ctx.quadraticCurveTo(width, height, width - r, height)
            ctx.lineTo(r, height)
            ctx.quadraticCurveTo(0, height, 0, height - r)
            ctx.lineTo(0, r)
            ctx.quadraticCurveTo(0, 0, r, 0)
            ctx.closePath()
            ctx.clip()
            ctx.globalAlpha = wave.strength
            ctx.fillStyle = wave.color
            ctx.beginPath()
            ctx.arc(wave.originX, wave.originY, wave.reach * wave.expansion, 0, 2 * Math.PI)
            ctx.fill()
            ctx.restore()
        }
    }
}
