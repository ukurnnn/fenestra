// Coordinates and capacities are logical pixels. Keep user's requested scale
// independent of the scale that fits this particular output right now.
function axis(length, first, last) {
    const budget = Math.max(0, Math.floor(length) - 1)
    if (first + last <= budget) return [first, last]
    const start = Math.floor(budget * first / (first + last))
    return [start, budget - start]
}

// Include each independently positioned surface once, even if the bar,
// island and dock all occupy the same side of one output.
function screenInsets(width, height, layouts, output) {
    const dockEdge = layouts.edge(output, "dock")
    const dock = dockEdge ? Math.round(layouts.settings(output, "dock").iconSize * 1.9) + 8 : 0
    return insets(width, height, layouts.edge(output, "bar"), layouts.inset(output), dockEdge, dock,
                  layouts.edge(output, "island"), layouts.islandThickness(output))
}

function insets(width, height, barEdge, bar, dockEdge, dock, islandEdge, island) {
    function reserve(edge) {
        return (edge === barEdge ? bar + 8 : 12) + (edge === dockEdge ? dock : 0)
            + (edge === islandEdge ? island : 0)
    }
    const x = axis(width, reserve("left"), reserve("right"))
    const y = axis(height, reserve("top"), reserve("bottom"))
    return { left: x[0], right: x[1], top: y[0], bottom: y[1] }
}

function fit(width, height, baseWidth, baseHeight, r) {
    return Math.max(0, Math.min((width - r.left - r.right) / Math.max(1, baseWidth),
                                (height - r.top - r.bottom) / Math.max(1, baseHeight)))
}

// Include the far boundary as a deliberate target: the widget's trailing edge
// can meet the outlined work area even when its size is not a cell multiple.
function clamp(value, lo, hi) {
    return Math.max(lo, Math.min(Math.max(lo, hi), value))
}
function snapAxis(value, lo, hi, step, enabled) {
    hi = Math.max(lo, hi)
    const v = clamp(value, lo, hi)
    if (!enabled || !(step > 0)) return v
    const lattice = clamp(lo + Math.round((v - lo) / step) * step, lo, hi)
    return (hi - v < Math.abs(v - lattice)) ? hi : lattice
}

// Split the guide texture around widget plates, not around the whole
// compositor surface. At most five horizontal bands / fifteen rectangles.
function guideRegions(area, first, second) {
    const w = area.width, h = area.height
    if (w <= 0 || h <= 0) return []
    const holes = []
    const cuts = [0, h]
    for (const box of [first, second]) {
        if (box.width <= 0 || box.height <= 0) continue
        const l = clamp(Math.floor(box.x - area.x) - 1, 0, w)
        const r = clamp(Math.ceil(box.x + box.width - area.x) + 1, 0, w)
        const t = clamp(Math.floor(box.y - area.y) - 1, 0, h)
        const b = clamp(Math.ceil(box.y + box.height - area.y) + 1, 0, h)
        if (l >= r || t >= b) continue
        holes.push({ l: l, r: r, t: t, b: b })
        cuts.push(t, b)
    }
    cuts.sort((a, b) => a - b)
    holes.sort((a, b) => a.l - b.l)
    const strips = []
    for (let i = 1; i < cuts.length; ++i) {
        const y = cuts[i - 1], bottom = cuts[i]
        if (bottom <= y) continue
        let x = 0
        for (const hole of holes) {
            if (hole.t >= bottom || hole.b <= y) continue
            if (hole.l > x) strips.push({ x: x, y: y, w: hole.l - x, h: bottom - y })
            x = Math.max(x, hole.r)
        }
        if (x < w) strips.push({ x: x, y: y, w: w - x, h: bottom - y })
    }
    return strips
}
