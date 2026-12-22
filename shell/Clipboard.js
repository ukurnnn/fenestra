function matches(items, query) {
    const words = query.toLowerCase().trim().split(/\s+/)
    return items.filter(item => words.every(word => item.text.toLowerCase().includes(word)))
}

function copy(id) {
    if (!/^[0-9]+$/.test(id)) return
    return ["bash", "-c", 'cliphist decode "$1" | wl-copy', "clipboard", id]
}
