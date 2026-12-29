import QtQuick
import Quickshell

Item {
    id: root
    implicitWidth: canvas.width
    implicitHeight: canvas.height

    // Keep the cell's width while it scrolls out of view. Only the reader
    // and painting follow its intersection with the horizontal overflow row.
    property Flickable viewport: null
    readonly property bool subscribed: visible && active && toolAvailable && CavaService.inViewport(root, viewport)
    Component.onCompleted: CavaService.attach(root)
    Component.onDestruction: CavaService.detach(root)

    readonly property int barCount: CavaService.barCount
    property int barWidth: 3
    property int barGap: 2
    property bool active: true
    readonly property bool toolAvailable: Dependencies.available("cava")
    visible: active && toolAvailable

    function repaintIfShown() {
        if (subscribed && canvas.available) canvas.requestPaint()
    }
    onSubscribedChanged: if (subscribed) Qt.callLater(repaintIfShown)
    Connections {
        target: CavaService
        enabled: root.subscribed
        function onFrameReady() { root.repaintIfShown() }
    }

    // A held tone no longer gives the Canvas incidental repaints. Recolor
    // right away on a theme change without waking the audio animation.
    Connections {
        target: Theme
        function onAccentChanged() { root.repaintIfShown() }
        function onMauveChanged() { root.repaintIfShown() }
        function onRedChanged() { root.repaintIfShown() }
        function onFgChanged() { root.repaintIfShown() }
    }

    Canvas {
        id: canvas
        width: root.barCount * (root.barWidth + root.barGap) - root.barGap
        height: 26
        antialiasing: true
        renderStrategy: Canvas.Cooperative
        contextType: "2d"

        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)

            var grad = ctx.createLinearGradient(0, height, 0, 0)
            grad.addColorStop(0, Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35))
            grad.addColorStop(0.4, Theme.accent.toString())
            grad.addColorStop(0.75, Theme.mauve.toString())
            grad.addColorStop(1, Theme.red.toString())

            var total = root.barCount * root.barWidth + (root.barCount - 1) * root.barGap
            var x0 = (width - total) / 2

            for (let i = 0; i < root.barCount; i++) {
                let v = Math.max(CavaService.smoothed[i], 0.06)   // минимальная «дышащая» высота
                let h = Math.max(2, v * (height - 3))
                let x = x0 + i * (root.barWidth + root.barGap)
                let y = height - h

                ctx.fillStyle = grad
                // ствол со скруглённым верхом
                ctx.beginPath()
                if (ctx.roundRect) { ctx.roundRect(x, y, root.barWidth, h, root.barWidth / 2) }
                else { ctx.rect(x, y, root.barWidth, h) }
                ctx.fill()

                // падающая шапка-пик
                let ph = CavaService.peaks[i] * (height - 3)
                if (ph > 2) {
                    ctx.fillStyle = Theme.fg.toString()
                    ctx.globalAlpha = 0.9
                    ctx.beginPath()
                    if (ctx.roundRect) { ctx.roundRect(x, height - ph - 2, root.barWidth, 2, 1) }
                    else { ctx.rect(x, height - ph - 2, root.barWidth, 2) }
                    ctx.fill()
                    ctx.globalAlpha = 1
                }
            }
        }
    }
}

