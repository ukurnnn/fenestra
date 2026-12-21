// The Control Center supplies all page IDs and aliases. The launcher can
// navigate to those pages, but a search result never executes a setting.
function normalize(text) {
    return String(text || "").toLowerCase().replace(/ё/g, "е").trim().replace(/\s+/g, " ")
}

function matches(query, pageList, index) {
    const q = normalize(query)
    const tokens = q ? q.split(" ") : []
    const aliases = Object.create(null)
    for (const entry of index) {
        if (!aliases[entry.page]) aliases[entry.page] = []
        aliases[entry.page].push(normalize(entry.label + " " + entry.kw))
    }
    const byId = Object.create(null)
    for (const page of pageList) byId[page.id] = page

    const results = []
    for (const page of pageList) {
        const label = normalize(page.label)
        const group = page.parentId ? byId[page.parentId] : page
        const section = group && group.section ? group.section : ""
        const pageText = normalize(page.id + " " + page.label + " " + section)
        let score = 0
        if (!q) score = 1
        else if (q === label || q === page.id) score = 40
        else if (label.startsWith(q)) score = 30
        else if (tokens.every(token => pageText.includes(token))) score = 20
        else if ((aliases[page.id] || []).some(alias => tokens.every(token => alias.includes(token)))) score = 10
        if (score) results.push({ page: page, section: section, score: score, order: results.length })
    }
    results.sort((a, b) => b.score - a.score || a.order - b.order)
    return results
}
