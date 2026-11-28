function push(history, value, max) {
    var limit = max > 0 ? max : 60
    var out = (history || []).slice()
    out.push(value)
    while (out.length > limit) out.shift()
    return out
}
