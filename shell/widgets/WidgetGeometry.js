// Coordinates and capacities are logical pixels. Keep user's requested scale
// independent of the scale that fits this particular output right now.
function axis(length, first, last) {
    const budget = Math.max(0, Math.floor(length) - 1)
    if (first + last <= budget) return [first, last]
    const start = Math.floor(budget * first / (first + last))
    return [start, budget - start]
}

function insets(width, height, barEdge, bar, dockEdge, dock) {
    function reserve(edge) {
        return (edge === barEdge ? bar + 8 : 12) + (edge === dockEdge ? dock : 0)
    }
    const x = axis(width, reserve("left"), reserve("right"))
    const y = axis(height, reserve("top"), reserve("bottom"))
    return { left: x[0], right: x[1], top: y[0], bottom: y[1] }
}

function fit(width, height, baseWidth, baseHeight, r) {
    return Math.max(0, Math.min((width - r.left - r.right) / Math.max(1, baseWidth),
                                (height - r.top - r.bottom) / Math.max(1, baseHeight)))
}
