.pragma library

// Keep the index and its legacy aliases intact. Exact/label matches win;
// terms can appear in either order and need not be adjacent in the aliases.
function normalized(value) {
    return String(value || "").toLowerCase().replace(/ё/g, "е").replace(/[^a-zа-я0-9]+/g, " ").trim()
}

function rank(query, entries) {
    const phrase = normalized(query)
    if (!phrase) return []
    const tokens = phrase.split(/\s+/)
    const matches = []
    for (let i = 0; i < entries.length; i++) {
        const entry = entries[i]
        const label = normalized(entry.label)
        const keywords = normalized(entry.kw)
        // Keep old substring search behavior for every individual token.
        if (!tokens.every(token => label.includes(token) || keywords.includes(token))) continue
        let score = label === phrase ? 10000 : label.startsWith(phrase) ? 3000 : label.includes(phrase) ? 2000 : 0
        if (keywords.includes(phrase)) score += 100
        const words = label.split(" ")
        for (const token of tokens)
            score += words.includes(token) ? 20 : words.some(w => w.startsWith(token)) ? 10 : label.includes(token) ? 5 : 0
        matches.push({ entry: entry, score: score, order: i })
    }
    matches.sort((a, b) => b.score - a.score || a.order - b.order)
    return matches.map(result => result.entry)
}
