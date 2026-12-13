.pragma library

// Выбор активного MPRIS-плеера.
//
// .pragma library: состояние (история isPlaying и текущий выбор) одно на
// весь процесс, чтобы бар и попап не расходились в приоритетах.
//
// Правило:
//   1) играющий плеер (если их несколько — последний начавший играть);
//   2) иначе последний игравший, теперь на паузе.
// Плееры без метаданных (нет title/artist) игнорируются, дубли одного
// приложения (одинаковый desktopEntry/identity) схлопываются в один.
// Порядок определяется историей isPlaying, а не порядком Mpris.players.
//
// Смена активного плеера выдерживается SWITCH_DELAY_MS: мгновенные события
// (трек оборвался в одном приложении, начался в другом) не дёргают бар.
// Пока задержка не истекла, choose() возвращает прежнего плеера и
// changing: true — вызывающая сторона должна переспросить после таймера.

var SWITCH_DELAY_MS = 300

var playStartedAt = {} // ключ приложения -> когда начал играть (ms)
var lastActiveAt = {}  // ключ приложения -> последняя активность (ms)
var wasPlaying = {}    // ключ приложения -> прошлое состояние isPlaying

var resolvedKey = ""   // приложение, которое реально выбрано сейчас
var pendingKey = ""    // приложение, на которое хотим переключиться
var pendingSince = 0   // когда появился кандидат pendingKey

function appKey(player) {
    if (!player) return ""
    var entry = String(player.desktopEntry || "").trim().toLowerCase()
    if (entry !== "") return entry
    var identity = String(player.identity || "").trim().toLowerCase()
    if (identity !== "") return identity
    return String(player.dbusName || "").trim().toLowerCase()
}

function trackActivity(players, now) {
    var list = players || []
    var seen = {}
    for (var i = 0; i < list.length; i++) {
        var key = appKey(list[i])
        if (key === "") continue
        seen[key] = true
        var playing = list[i].isPlaying === true
        if (playing && wasPlaying[key] !== true) {
            playStartedAt[key] = now
            lastActiveAt[key] = now
        } else if (playing) {
            lastActiveAt[key] = now
        } else if (wasPlaying[key] === true) {
            lastActiveAt[key] = now
        }
        wasPlaying[key] = playing
    }
    // Игрок пропал из списка — следующее появление считаем новым стартом.
    for (var k in wasPlaying) {
        if (!seen[k]) delete wasPlaying[k]
    }
}

function isFreshPlayer(candidate, isFresh) {
    if (!candidate) return false
    if (typeof isFresh === "function") return isFresh(candidate) === true
    return ((candidate.trackTitle && candidate.trackTitle !== "") ||
            (candidate.trackArtist && candidate.trackArtist !== ""))
}

// Без метаданных и остановленные не показываем и не выбираем.
function freshList(players, isFresh) {
    var list = players || []
    var out = []
    for (var i = 0; i < list.length; i++) {
        if (isFreshPlayer(list[i], isFresh)) out.push(list[i])
    }
    return out
}

// Один представитель на приложение: играющий важнее паузы.
function withoutDuplicates(list) {
    var byKey = {}
    var keys = []
    for (var i = 0; i < list.length; i++) {
        var key = appKey(list[i])
        if (key === "") key = "player-" + i
        if (!(key in byKey)) {
            byKey[key] = list[i]
            keys.push(key)
            continue
        }
        if (list[i].isPlaying === true && byKey[key].isPlaying !== true) {
            byKey[key] = list[i]
        }
    }
    var out = []
    for (var j = 0; j < keys.length; j++) out.push(byKey[keys[j]])
    return out
}

function findByKey(list, key) {
    for (var i = 0; i < list.length; i++) {
        if (appKey(list[i]) === key) return list[i]
    }
    return null
}

function candidates(players, isFresh) {
    return withoutDuplicates(freshList(players, isFresh))
}

function choose(players, pinnedId, isFresh) {
    var list = players || []
    var now = Date.now()
    trackActivity(list, now)

    var pinned = pinnedId || ""
    var pool = candidates(list, isFresh)
    var best = null

    // Ручной выбор пользователя (чип источника) важнее правила.
    if (pinned !== "") {
        for (var p = 0; p < pool.length; p++) {
            if (String(pool[p].identity || "") === pinned) {
                best = pool[p]
                break
            }
        }
        if (!best) pinned = ""
    }

    if (!best) {
        // 1) Играющие: последний начавший играть.
        var startedBest = -1
        for (var i = 0; i < pool.length; i++) {
            if (pool[i].isPlaying !== true) continue
            var started = playStartedAt[appKey(pool[i])] || 0
            if (started > startedBest) {
                startedBest = started
                best = pool[i]
            }
        }
        // 2) Никто не играет: последний игравший (теперь на паузе).
        if (!best) {
            var activeBest = -1
            for (var j = 0; j < pool.length; j++) {
                var active = lastActiveAt[appKey(pool[j])] || 0
                if (active > activeBest) {
                    activeBest = active
                    best = pool[j]
                }
            }
        }
    }

    var bestKey = best ? appKey(best) : ""

    if (pinned !== "" || bestKey === "" || resolvedKey === "" || bestKey === resolvedKey) {
        resolvedKey = bestKey
        pendingKey = ""
        return { player: best, pinnedId: pinned, changing: false }
    }

    var previous = findByKey(pool, resolvedKey)
    if (!previous) {
        // Прежний игрок исчез — ждать нечего.
        resolvedKey = bestKey
        pendingKey = ""
        return { player: best, pinnedId: pinned, changing: false }
    }

    if (pendingKey !== bestKey) {
        pendingKey = bestKey
        pendingSince = now
    }
    if (now - pendingSince >= SWITCH_DELAY_MS) {
        resolvedKey = bestKey
        pendingKey = ""
        return { player: findByKey(pool, bestKey), pinnedId: pinned, changing: false }
    }

    return { player: previous, pinnedId: pinned, changing: true }
}
