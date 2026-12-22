.pragma library

// PwNode.audio, isStream and isSink are real Quickshell graph properties.
// Names are arbitrary (USB/headsets, JACK and virtual nodes in particular).
function outputs(nodes) {
    return (nodes || []).filter(n => n && n.audio && !n.isStream && n.isSink)
}
function inputs(nodes) {
    return (nodes || []).filter(n => n && n.audio && !n.isStream && !n.isSink)
}
function streams(nodes) {
    // Includes both playback and capture clients. An app called “monitor”
    // is not a device, and a recording client legitimately accepts audio.
    return (nodes || []).filter(n => n && n.audio && n.isStream)
}
function label(node, fallback) {
    if (!node) return fallback
    const p = node.properties || {}
    const app = p["application.name"] || ""
    const media = p["media.name"] || ""
    return app && media && app !== media ? app + " · " + media
        : app || media || node.description || node.nickname || node.name || fallback
}
