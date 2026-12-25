.pragma library

// IPC snapshots contain only JSON data. Compare structurally (object key order
// is not significant); avoid serializing the same large window list again.
// This keeps unchanged QML models and their dependent bindings untouched.
function same(a, b) {
    if (a === b) return true
    if (!a || !b || typeof a !== "object" || typeof b !== "object") return false
    if (Array.isArray(a) || Array.isArray(b)) {
        return Array.isArray(a) && Array.isArray(b) && a.length === b.length
            && a.every((value, i) => same(value, b[i]))
    }
    const keys = Object.keys(a)
    return keys.length === Object.keys(b).length && keys.every(key =>
        Object.prototype.hasOwnProperty.call(b, key) && same(a[key], b[key]))
}
