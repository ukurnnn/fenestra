import QtQuick

// Fixed sample slots: two readings must not look like a full minute of history.
// SystemStats owns sampling; this view only draws when a visible value changes.
Canvas {
    id: graph
    required property var samples
    required property color ink
    required property int slots
    property real ceiling: 100
    property bool active: false
    property bool detailed: false
    Accessible.ignored: true

    function redraw() { if (active && visible && available) requestPaint() }
    onSamplesChanged: redraw()
    onInkChanged: redraw()
    onSlotsChanged: redraw()
    onCeilingChanged: redraw()
    onDetailedChanged: redraw()
    onWidthChanged: redraw()
    onHeightChanged: redraw()
    onActiveChanged: redraw()
    onVisibleChanged: redraw()
    onAvailableChanged: redraw()

    onPaint: {
        const c = getContext("2d")
        c.clearRect(0, 0, width, height)
        if (!active || width < 6 || height < 6 || ceiling <= 0) return
        const pad = 3, w = width - 2 * pad, h = height - 2 * pad
        const capacity = Math.max(2, slots), count = Math.min(capacity, samples.length)
        c.lineWidth = 1
        c.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, detailed ? 0.18 : 0.20)
        c.beginPath()
        c.moveTo(pad, height - pad); c.lineTo(width - pad, height - pad)
        if (detailed) { c.moveTo(pad, pad + h/2); c.lineTo(width-pad, pad + h/2) }
        c.stroke()
        if (!count) return
        c.lineWidth = detailed ? 2 : 1.6
        c.lineCap = "round"; c.lineJoin = "round"
        c.strokeStyle = ink
        c.beginPath()
        let x = 0, y = 0, run = false
        for (let i = 0; i < count; ++i) {
            const sample = samples[samples.length-count+i]
            if (!Number.isFinite(sample)) { run = false; continue }
            x = pad + (capacity - count + i) * w / (capacity - 1)
            y = pad + (1 - Math.max(0, Math.min(ceiling, sample)) / ceiling) * h
            if (run) c.lineTo(x, y); else c.moveTo(x, y)
            run = true
        }
        c.stroke()
        if (run) {
            c.fillStyle = ink
            c.beginPath(); c.arc(x, y, detailed ? 2.8 : 2, 0, 2 * Math.PI); c.fill()
        }
    }
}
