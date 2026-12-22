function normalize(s) {
    return String(s == null ? "" : s).toLowerCase().replace(/ё/g, "е").trim().replace(/\s+/g, " ")
}

function termsMatch(hay, query) {
    const words = normalize(query).split(" ")
    const text = normalize(hay)
    return words.every(w => !w || text.indexOf(w) !== -1)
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
        if (!termsMatch(title + " " + app + " " + workspace, q)) continue
        let score = !q ? 0 : title === q ? 1200 : app === q ? 1150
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
        : row.type === "extension" ? row.aliasId : row.value || row.title
    return row.type + ":" + String(id)
}

function ranked(rows, limit) {
    return rows.sort((a, b) => (b.score || 0) - (a.score || 0)
        || String(a.title || a.app?.name || "").localeCompare(String(b.title || b.app?.name || ""))
        || key(a).localeCompare(key(b))).slice(0, limit)
}
