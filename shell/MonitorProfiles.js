// Stored coordinates are fractions of the logical output, never buffer pixels.
// Keep this independent of QML objects so reordering or losing an output is
// a pure resolution step, never a write to the user's layout.
const parts = ["bar", "dock", "island", "clock", "stats", "extensions", "grid"]
const edges = ["top", "bottom", "left", "right"]
const corners = ["top-left", "top-right", "bottom-left", "bottom-right", "custom"]

function hardwareId(screen, info) {
    const serial = String(info?.serial || screen.serialNumber || "").trim()
    if (!serial || /^(?:(?:0x)?0+|unknown|none|null|n\/a|unspecified)$/i.test(serial)) return ""
    const id = "edid:" + [info?.model || screen.model || "", serial]
        .map(v => encodeURIComponent(String(v).trim())).join(":")
    return validId(id) ? id : ""
}

function ids(screens, metadata, profiles) {
    const hardware = screens.map(s => hardwareId(s, metadata[s.name]))
    return screens.map((s, i) => {
        const connector = "port:" + encodeURIComponent(s.name)
        const id = hardware[i]
        // Some identical panels advertise the same placeholder serial. Retain
        // their connector keys even after one of the twins is disconnected.
        if (!id || hardware.indexOf(id) !== hardware.lastIndexOf(id) || (!profiles[id] && profiles[connector]))
            return validId(connector) ? connector : ""
        return id
    })
}

function validId(id) {
    return typeof id === "string" && /^(edid|port):[^\x00-\x20\x7f]{1,512}$/.test(id)
}

function cleanPart(part, value, modules) {
    if (!value || typeof value !== "object" || Array.isArray(value)) return null
    const result = {}
    function choice(key, allowed) {
        if (allowed.includes(value[key])) result[key] = value[key]
    }
    function flag(key) {
        if (typeof value[key] === "boolean") result[key] = value[key]
    }
    function number(key, low, high, integer) {
        const n = value[key]
        if (Number.isFinite(n) && (!integer || Number.isInteger(n)))
            result[key] = Math.max(low, Math.min(high, n))
    }
    if (part === "grid") {
        flag("visible")
        flag("snap")
        choice("size", [16, 24, 32, 48, 64])
    } else flag("enabled")
    if (part === "clock" || part === "stats") {
        choice("position", corners)
        number("x", 0, 1)
        number("y", 0, 1)
        number("scale", 0.7, 1.8)
        if (part === "clock") {
            choice("style", ["digital", "analog", "minimal"])
            flag("showSeconds")
        } else {
            choice("mode", ["rings", "graph", "minimal"])
            choice("orientation", ["row", "column"])
        }
    } else if (part === "extensions") {
        choice("position", ["auto", "left", "right"])
    } else if (part !== "grid") {
        choice("position", edges)
        if (part === "dock") {
            number("iconSize", 24, 56, true)
            if (Array.isArray(value.pinnedApps)) {
                const pins = []
                for (const raw of value.pinnedApps) {
                    if (typeof raw !== "string") continue
                    let key = raw.trim().toLowerCase()
                    if (!key || key.length > 255 || /[\x00-\x1f\x7f/]/.test(key)) continue
                    if (!key.endsWith(".desktop")) key += ".desktop"
                    if (!pins.includes(key)) pins.push(key)
                    if (pins.length === 128) break
                }
                result.pinnedApps = pins
            }
            flag("magnification")
            number("zoomPercent", 10, 100, true)
            number("zoomRadius", 2, 5, true)
            number("zoomSpeed", 50, 200, true)
        } else {
            flag("compact")
            if (part === "bar") {
                flag("showSeconds")
                choice("style", ["islands", "dynamic", "full", "monolithic"])
                choice("workspaceStyle", ["pills", "beads", "tabs"])
                if (Array.isArray(value.hiddenModules))
                    result.hiddenModules = modules.filter(m => value.hiddenModules.includes(m))
                // Modern bar configs may deliberately omit modules. Require
                // all sections, not a particular list of visible modules.
                const sections = ["left", "center", "right"]
                if (sections.every(key => Array.isArray(value.moduleOrder?.[key]))) {
                    const order = {}, seen = []
                    for (const section of sections) {
                        order[section] = []
                        const list = value.moduleOrder[section]
                        for (const key of list) {
                            if (!modules.includes(key) || seen.includes(key)) continue
                            seen.push(key)
                            order[section].push(key)
                        }
                    }
                    result.moduleOrder = order
                }
            }
        }
    }
    return Object.keys(result).length ? result : null
}

function sanitize(raw, modules) {
    const out = {}
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) return out
    for (const id of Object.keys(raw)) {
        if (!validId(id) || !raw[id]) continue
        const profile = {}
        for (const part of parts) {
            const item = cleanPart(part, raw[id][part], modules)
            if (item) profile[part] = item
        }
        if (Object.keys(profile).length) out[id] = profile
        if (Object.keys(out).length >= 64) break
    }
    return out
}

// A destination already displaying this kind of panel wins. Otherwise borrow
// one absent panel, never more than one, and keep the original profile intact.
function resolve(profiles, connected, fallback, id, part, defaults) {
    const owners = Object.keys(profiles).filter(k => profiles[k][part]?.enabled === true)
    const local = profiles[id]?.[part]
    if (owners.length) {
        if (id === fallback && !owners.some(k => connected.includes(k)))
            return Object.assign({}, defaults, profiles[owners.sort()[0]][part])
        return Object.assign({}, defaults, {enabled: false}, local)
    }
    // An explicit all-off decision also applies to newly connected displays.
    const assigned = Object.keys(profiles).some(k => profiles[k][part]?.enabled !== undefined)
    return Object.assign({}, defaults, assigned ? {enabled: false} : {}, local)
}
