function parseRows(raw) {
    try {
        const rows = JSON.parse(raw || "null")
        return Array.isArray(rows) ? rows.filter(row => row && /^[0-9]+$/.test(row.id)
            && typeof row.text === "string") : null
    } catch (e) { return null }
}

function matches(items, query) {
    const words = String(query || "").toLowerCase().replace(/ё/g, "е").trim().split(/\s+/)
    return items.filter(item => {
        const hay = (item.text + (item.kind === "image" ? " image picture изображение картинка " + item.format + " " + item.dimensions : ""))
            .toLowerCase().replace(/ё/g, "е")
        return words.every(word => hay.includes(word))
    })
}

function copy(id, sensitive) {
    if (!/^[0-9]+$/.test(id)) return null
    return ["bash", "-o", "pipefail", "-c",
        sensitive ? 'cliphist decode "$1" | wl-copy --sensitive' : 'cliphist decode "$1" | wl-copy', "clipboard", String(id)]
}
