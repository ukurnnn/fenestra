.pragma library

// Data-only schema. No commands, patterns, implicit opt-in or notification content.
var kinds = ["app", "workspace", "monitor", "bluetooth", "power"]
var actions = ["dnd", "private"]
var limit = 32

function rule(kind, raw, action, enabled) {
    if (kinds.indexOf(kind) < 0 || actions.indexOf(action) < 0 || typeof enabled !== "boolean" ||
            typeof raw !== "string" || /[\x00-\x1f\x7f]/.test(raw)) return null
    let value = raw.trim()
    if (!value || Array.from(value).length > 128) return null
    if (kind === "bluetooth") {
        if (!/^(?:[a-f0-9]{2}:){5}[a-f0-9]{2}$/i.test(value)) return null
        value = value.toUpperCase()
    }
    return { kind, value, action, enabled }
}

function same(a, b) { return a.kind === b.kind && a.value === b.value && a.action === b.action }

function clean(raw) {
    const out = []
    if (!Array.isArray(raw)) return out
    for (const it of raw) {
        const r = it && rule(it.kind, it.value, it.action, it.enabled)
        if (r && !out.some(other => same(other, r))) out.push(r)
        if (out.length === limit) break
    }
    return out
}
