.pragma library

function validId(id) {
    return Number.isSafeInteger(id) && id > 0
}

function lookup(items, id) {
    return validId(id) ? (items || []).find(item => item && item.id === id) || null : null
}

function normalize(text) {
    return String(text || "").toLowerCase().replace(/ё/g, "е").trim()
}

function windowsFor(windows, workspaceId, query) {
    const tokens = normalize(query).split(/\s+/).filter(Boolean)
    return (windows || []).filter(w => {
        if (!w || !validId(w.id) || (workspaceId !== null && w.workspace_id !== workspaceId))
            return false
        const haystack = normalize(String(w.title || "") + " " + String(w.app_id || ""))
        return tokens.every(token => haystack.indexOf(token) !== -1)
    }).sort((a, b) => Number(!!b.is_focused) - Number(!!a.is_focused)
        || String(a.title || a.app_id || "").localeCompare(String(b.title || b.app_id || ""))
        || a.id - b.id)
}

function workspacesFor(workspaces) {
    return (workspaces || []).filter(w => w && validId(w.id))
        .sort((a, b) => Number(!!b.is_focused) - Number(!!a.is_focused)
            || String(a.output || "").localeCompare(String(b.output || ""))
            || Number(a.idx || 0) - Number(b.idx || 0) || a.id - b.id)
}

function focusWindow(windows, id) {
    return lookup(windows, id) ? { Action: { FocusWindow: { id: id } } } : null
}

function focusWorkspace(workspaces, id) {
    return lookup(workspaces, id) ? { Action: { FocusWorkspace: { reference: { Id: id } } } } : null
}

function moveWindow(windows, workspaces, id, destination) {
    const window = lookup(windows, id)
    if (!window || !lookup(workspaces, destination) || window.workspace_id === destination)
        return null
    return { Action: { MoveWindowToWorkspace: {
        window_id: id, reference: { Id: destination }, focus: false
    } } }
}
