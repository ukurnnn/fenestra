function normalizePosition(value) {
    var v = String(value == null ? "" : value).trim().toLowerCase()
    if (v === "bottom" || v === "left" || v === "right" || v === "top") return v
    return "bottom"
}

function clampIconSize(value) {
    var n = parseInt(value)
    if (isNaN(n)) return 36
    return Math.max(24, Math.min(56, n))
}

// Solve the *painted* icon intervals together, not just the stable cells.
// A shared progress and pointer position make the solution continuous;
// independent per-pin animations could violate the spacing in between frames.
function magnification(count, pitch, cell, artwork, offset, viewport, padding, crowded,
                       pointer, radius, gain, gap) {
    if (count < 1 || gain <= 0 || viewport <= 0 || artwork <= 0) return {}
    const low = offset - (crowded ? 0 : Math.max(0, padding - 2))
    const high = offset + viewport + (crowded ? 0 : Math.max(0, padding - 2))
    const half = artwork / 2
    let lo = low, hi = high, extra = 0
    const pins = []
    // Keep partly visible icons in the Flickable's original clip. Reserve
    // their visible pixels so the lifted neighbors never cover them/cues.
    for (let i = 0; i < count; ++i) {
        const axis = cell / 2 + pitch * i
        if (axis + half <= low || axis - half >= high) continue
        if (axis - half < low) { lo = Math.max(lo, axis + half + gap); continue }
        if (axis + half > high) { hi = Math.min(hi, axis - half - gap); continue }
        const distance = (axis - pointer) / pitch
        const phase = Math.min(1, Math.abs(distance) / radius)
        const expansion = gain * (1 + Math.cos(Math.PI * phase)) / 2
        const spread = Math.sign(distance) * gain * cell
            * (phase + Math.sin(Math.PI * phase) / Math.PI) * Math.min(1.2, radius * 0.30)
        extra += artwork * expansion
        pins.push({index:i, axis:axis, expansion:expansion, spread:spread})
    }
    const n = pins.length
    if (!n || extra <= 0) return {}
    // Preserve full peak magnification whenever all intervals fit. When
    // they do not, shorten the common gain rather than throwing edge icons
    // outside the lens or letting the enlarged neighbors cover each other.
    const amount = Math.max(0, Math.min(1, (hi - lo - n * artwork - (n - 1) * gap) / extra))
    let previous = lo - gap
    for (const p of pins) {
        p.expansion *= amount
        p.half = half * (1 + p.expansion)
        p.center = Math.max(previous + gap + p.half, p.axis + p.spread * amount)
        previous = p.center + p.half
    }
    let next = hi + gap
    const result = {}
    for (let i = n - 1; i >= 0; --i) {
        const p = pins[i]
        p.center = Math.min(p.center, next - gap - p.half)
        next = p.center - p.half
        result[p.index] = { expansion:p.expansion, push:p.center - p.axis }
    }
    return result
}
