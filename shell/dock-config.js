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
