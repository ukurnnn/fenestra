.pragma library

// Keep in step with tools/hypr_ipc.py:selected_backend. Nested sessions may
// inherit both sockets: never guess which compositor should receive an action.
function select(desktop, niriSocket, runtime, signature) {
    const niri = String(niriSocket || "").startsWith("/")
    const hypr = String(runtime || "").startsWith("/") && /^[A-Za-z0-9._-]+$/.test(signature || "")
            && signature !== "." && signature !== ".."
    const tokens = String(desktop || "").toLowerCase().split(":").map(t => t.trim()).filter(t => t)
    if (tokens.length) {
        const wantsNiri = tokens.includes("niri"), wantsHypr = tokens.includes("hyprland")
        if (wantsNiri === wantsHypr) return "unknown"
        return wantsNiri && niri ? "niri" : wantsHypr && hypr ? "hyprland" : "unknown"
    }
    return niri === hypr ? "unknown" : niri ? "niri" : "hyprland"
}
