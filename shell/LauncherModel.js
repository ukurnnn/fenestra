function normalize(s) {
    return String(s == null ? "" : s).toLowerCase().replace(/ё/g, "е").trim().replace(/\s+/g, " ")
}

function termsMatch(hay, query) {
    const words = normalize(query).split(" ")
    const text = normalize(hay)
    return words.every(w => !w || text.indexOf(w) !== -1)
}

// Prefer contiguous runs and initials over scattered characters. Keep indices
// so that ranking and the visual hint agree even on non-contiguous matches.
function match(text, query) {
    const q = normalize(query)
    const name = String(text).toLowerCase().replace(/ё/g, "е")
    if (!q || q.length > 80) return null
    const start = name.indexOf(q)
    if (start >= 0) return {score: 90, indices: Array.from({length:q.length}, (_, i) => start+i)}
    if (q.length < 3) return null
    let score = 45, last = -1
    const indices = []
    for (const c of q) {
        if (c === " ") continue
        const i = name.indexOf(c, last + 1)
        if (i < 0) return null
        score += (i === last+1 ? 5 : 0) + (!i || /[\s._-]/.test(name[i-1]) ? 9 : 0)
                 - Math.min(12, i-last-1)
        last = i
        indices.push(i)
    }
    return score > 0 ? {score: Math.min(88, score), indices} : null
}

function marked(title, query) {
    const positions = match(title, query)?.indices || []
    let out = "", active = false
    for (let i = 0; i < title.length; ++i) {
        const next = positions.includes(i)
        if (active !== next) out += next ? "<u>" : "</u>"
        active = next
        out += ({"<":"&lt;", ">":"&gt;", "&":"&amp;"})[title[i]] || title[i]
    }
    return out + (active ? "</u>" : "")
}

function rankWindows(windows, spaces, query) {
    const q = normalize(query)
    const result = []
    const byId = Object.create(null)
    for (const ws of spaces || []) if (ws) byId[ws.id] = ws
    for (const w of windows || []) {
        if (!w || !Number.isSafeInteger(w.id) || w.id <= 0) continue
        const title = normalize(w.title), app = normalize(w.app_id)
        const ws = byId[w.workspace_id]
        const workspace = ws ? String(ws.name || ws.idx || "") : ""
        const terms = termsMatch(title + " " + app + " " + workspace, q)
        const fuzzy = terms ? null : match(title, q) || match(app, q)
        if (!terms && !fuzzy) continue
        let score = fuzzy ? fuzzy.score : !q ? 0 : title === q ? 1200 : app === q ? 1150
            : title.startsWith(q) ? 830 : app.startsWith(q) ? 710
            : title.includes(q) ? 540 : 320
        if (w.is_focused) score += 12
        result.push({window: w, workspace: workspace, score: score})
    }
    return result.sort((a, b) => b.score - a.score
            || normalize(a.window.title).localeCompare(normalize(b.window.title)) || a.window.id - b.window.id)
}

function runningIds(windows) {
    const result = Object.create(null)
    for (const w of windows || []) if (w && w.app_id) result[normalize(w.app_id).replace(/\.desktop$/, "")] = true
    return result
}

// Keep keyboard focus attached to a result, not a row number, during live model updates.
function key(row) {
    if (!row || row.type === "info") return ""
    const id = row.type === "app" ? row.app.id : row.type === "window" ? row.windowId
        : row.type === "settings" ? row.pageId : row.type === "action" ? row.actionId
        : row.type === "extension" ? row.aliasId : row.path || row.clipId || row.value || row.title
    return row.type + ":" + String(id)
}

function ranked(rows, limit) {
    return rows.sort((a, b) => (b.score || 0) - (a.score || 0)
        || String(a.title || a.app?.name || "").localeCompare(String(b.title || b.app?.name || ""))
        || key(a).localeCompare(key(b))).slice(0, limit)
}
