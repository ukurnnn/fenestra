.pragma library

var limit = 16
var triggers = ["app", "workspace", "monitor", "time"]
var actions = ["classic", "material", "glass", "reduce-motion", "dnd"]

function empty() { return {version: 1, enabled: false, rules: []} }
function validValue(trigger, value) {
    if (!triggers.includes(trigger) || typeof value !== "string" || !value ||
            value.length > 128 || value !== value.trim() || /[\x00-\x1f\x7f-\x9f]/.test(value)) return false
    if (trigger !== "time") return true
    const clock = /^([01]\d|2[0-3]):[0-5]\d-([01]\d|2[0-3]):[0-5]\d$/
    return clock.test(value) && value.slice(0, 5) !== value.slice(6)
}
function matches(rule, context) {
    if (!validValue(rule.trigger, rule.value)) return false
    switch (rule.trigger) {
    case "app": return rule.value === context.app
    case "workspace": return rule.value === context.workspace
    case "monitor": return context.monitors.includes(rule.value)
    case "time": {
        const a = rule.value.slice(0, 5), b = rule.value.slice(6), now = context.clock
        if (!now) return false
        return a < b ? a <= now && now < b : a <= now || now < b
    }
    default: return false
    }
}
function channel(action) {
    return action === "dnd" ? "quiet" : action === "reduce-motion" ? "motion" : "style"
}
function select(rules, context) {
    const picked = {style: null, motion: null, quiet: null}
    for (const rule of rules) {
        const key = channel(rule.action)
        if (!picked[key] && rule.enabled && actions.includes(rule.action) && matches(rule, context))
            picked[key] = rule
    }
    return picked
}
function signature(rule) {
    return rule ? JSON.stringify([rule.id, rule.trigger, rule.value, rule.action]) : ""
}
