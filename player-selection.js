function isFreshPlayer(candidate, isFresh) {
    if (!candidate) return false
    if (typeof isFresh === "function") return isFresh(candidate) === true
    return ((candidate.trackTitle && candidate.trackTitle !== "") ||
            (candidate.trackArtist && candidate.trackArtist !== ""))
}

function choose(players, pinnedId, isFresh) {
    var list = players || []
    var pin = pinnedId || ""
    var chosen = null

    if (pin !== "") {
        for (var p = 0; p < list.length; p++) {
            if (String(list[p].identity || "") === pin) {
                chosen = list[p]
                break
            }
        }
        if (!chosen) pin = ""
    }

    if (!chosen) {
        for (var i = 0; i < list.length; i++) {
            if (list[i].isPlaying && isFreshPlayer(list[i], isFresh)) {
                chosen = list[i]
                break
            }
        }
    }

    if (!chosen) {
        for (var j = 0; j < list.length; j++) {
            if (isFreshPlayer(list[j], isFresh)) {
                chosen = list[j]
                break
            }
        }
    }

    return { player: chosen, pinnedId: pin }
}
