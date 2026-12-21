pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "LauncherSettingsSearch.js" as SettingsSearch
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: launcher

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: false
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: launcher.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    BackgroundEffect.blurRegion: Region {
        Region { item: launcher.visible && Theme.glassEnabled && Theme.glassBlur ? launcherBox : null; radius: 14 }
    }

    property var allApps: []
    property var displayItems: []
    property string searchText: ""
    property int maxSearchResults: 12
    property string mode: "apps"
    property var usageTimestamps: ({})
    property var niriWindows: []
    property var clipboardItems: []
    property var settingsPages: []
    property var settingsIndex: []
    signal settingsRequested(string page)
    onSettingsPagesChanged: if (visible && mode === "settings") filterApps(searchText)
    onSettingsIndexChanged: if (visible && mode === "settings") filterApps(searchText)

    readonly property string repoDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")
    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string configDir: configHome + "/quickshell"
    readonly property string stateHome: {
        var xdg = Quickshell.env("XDG_STATE_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.local/state")
    }
    readonly property string stateDir: stateHome + "/quickshell"
    readonly property string usageFile: stateDir + "/usage.json"
    readonly property string defaultUsageFile: repoDir + "/usage.default.json"

    property var blacklist: [
        "avahi", "bssh", "bvnc", "qv4l2", "qvidcap",
        "kdeconnect", "xterm", "uxterm", "htop",
        "java", "openjdk", "jconsole", "jshell",
        "qdbusviewer", "linguist", "designer", "assistant",
        "pinentry-qt"
    ]

    Component.onCompleted: {
        // Set the namespace after construction, before the first map (Quickshell #1411).
        launcher.WlrLayershell.namespace = "quickshell-launcher"
        loadUsage()
        refreshRunningApps()
    }

    property int appLoadRetries: 0

    Timer {
        id: appsRetryTimer
        interval: 500
        running: false
        repeat: true
        onTriggered: {
            launcher.appLoadRetries++
            launcher.loadApps()
        }
    }

    Timer {
        interval: 500
        running: true
        repeat: false
        onTriggered: { if (launcher.allApps.length === 0) launcher.loadApps() }
    }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() { launcher.loadApps() }
    }

    // Windows in the current user's Niri session only. This avoids promoting
    // system services or background helpers to the top of the launcher.
    property var runningApps: ({})
    property var exeCounts: ({})

    // Список окон нужен только при открытом лаунчере: при открытии его
    // обновляет onVisibleChanged, а в скрытом состоянии опрос niri не нужен.
    Timer {
        id: runningAppsTimer
        interval: 10000
        running: launcher.visible
        repeat: true
        onTriggered: launcher.refreshRunningApps()
    }

    Timer {
        id: postLaunchRefreshTimer
        interval: 1500
        running: false
        repeat: false
        onTriggered: launcher.refreshRunningApps()
    }

    Process {
        id: runningAppsProc
        command: ["niri", "msg", "--json", "windows"]
        stdout: StdioCollector {
            onStreamFinished: {
                var ids = {}
                var wins = []
                try {
                    let windows = JSON.parse(this.text || "[]")
                    for (let i = 0; i < windows.length; i++) {
                        let w = windows[i] || {}
                        if (w.app_id) ids[launcher.norm(String(w.app_id).replace(/\.desktop$/, ""))] = true
                        if (w.id !== undefined)
                            wins.push({
                                id: w.id,
                                title: String(w.title || ""),
                                appId: String(w.app_id || ""),
                                workspaceId: w.workspace_id !== undefined ? w.workspace_id : 0,
                                focused: w.is_focused === true
                            })
                    }
                } catch (e) {}
                launcher.niriWindows = wins
                launcher.runningApps = ids
                launcher.refreshRanking()
            }
        }
    }

    function refreshRunningApps() { runningAppsProc.running = true }

    function refreshRanking() {
        allApps.sort(compareApps)
        if (launcher.mode === "apps" || launcher.mode === "search") launcher.filterApps(launcher.searchText || "")
    }

    FileView {
        id: usageFileView
        path: launcher.usageFile
        preload: true
        printErrors: false
        onLoaded: {
            try {
                let parsed = JSON.parse(usageFileView.text())
                launcher.usageTimestamps = (parsed && typeof parsed === "object") ? parsed : ({})
            } catch (e) {
                launcher.usageTimestamps = ({})
            }
            launcher.loadApps()
        }
        onLoadFailed: function(error) { defaultUsageFileView.reload() }
    }

    FileView {
        id: defaultUsageFileView
        path: launcher.defaultUsageFile
        preload: false
        printErrors: false
        onLoaded: {
            try {
                let parsed = JSON.parse(defaultUsageFileView.text())
                launcher.usageTimestamps = (parsed && typeof parsed === "object") ? parsed : ({})
            } catch (e) {
                launcher.usageTimestamps = ({})
            }
            launcher.loadApps()
        }
        onLoadFailed: function(error) {
            launcher.usageTimestamps = ({})
            launcher.loadApps()
        }
    }

    function loadUsage() { usageFileView.reload() }

    function saveUsage() {
        try {
            let json = JSON.stringify(usageTimestamps).replace(/'/g, "'\\''")
            let dir = launcher.stateDir.replace(/'/g, "'\\''")
            let path = launcher.usageFile.replace(/'/g, "'\\''")
            usageWriteProc.command = ["bash", "-lc", "mkdir -p '" + dir + "' && printf '%s' '" + json + "' > '" + path + "'"]
            usageWriteProc.running = true
        } catch (e) {}
    }

    Process { id: usageWriteProc; command: ["bash", "-c", "true"]; running: false }

    function frecencyScore(appId) {
        var stamps = usageTimestamps[appId]
        if (!stamps || stamps.length === 0) return 0
        var now = Math.floor(Date.now() / 1000)
        var score = 0
        for (let i = 0; i < stamps.length; i++) {
            let ageDays = (now - stamps[i]) / 86400
            if (ageDays < 0 || ageDays > 90) continue
            if (ageDays <= 4)       score += 100
            else if (ageDays <= 14) score += 70
            else if (ageDays <= 31) score += 50
            else                    score += 30
        }
        return score
    }

    function recordLaunch(appId) {
        var id = appId || ""
        if (id === "") return
        var now = Math.floor(Date.now() / 1000)
        var cutoff = now - 90 * 86400
        var newTimestamps = Object.assign({}, usageTimestamps)
        var stamps = (newTimestamps[id] || []).slice()
        stamps = stamps.filter(function(ts) { return ts >= cutoff })
        stamps.push(now)
        newTimestamps[id] = stamps
        usageTimestamps = newTimestamps
        saveUsage()
    }

    function norm(s) { return (s === undefined || s === null ? "" : ("" + s)).toLowerCase().trim() }

    function entryKeys(entry) {
        var keys = []
        if (entry.id) keys.push(norm(String(entry.id).replace(/\.desktop$/, "")))
        if (entry.startupClass) keys.push(norm(entry.startupClass))
        var cmd = entry.command || []
        if (cmd.length > 0) {
            let exe = norm(String(cmd[0]).split("/").pop().replace(/\.[^.]+$/, ""))
            let generic = ["steam", "flatpak", "env", "bash", "sh", "nohup", "gtk-launch", "xdg-open"]
            let isUrlLauncher = (entry.execString || "").indexOf("://") !== -1
            // Only use the executable name when it is unique to this entry.
            // Otherwise thunar-bulk-rename etc. would match the running Thunar.
            if (exe !== "" && !isUrlLauncher && generic.indexOf(exe) === -1 && launcher.exeCounts[exe] === 1)
                keys.push(exe)
        }
        return keys
    }

    function isRunningByUser(entry) {
        if (!entry) return false
        var keys = entryKeys(entry)
        for (let i = 0; i < keys.length; i++)
            if (keys[i] !== "" && runningApps[keys[i]]) return true
        return false
    }

    function compareApps(a, b) {
        var ra = launcher.isRunningByUser(a) ? 1 : 0
        var rb = launcher.isRunningByUser(b) ? 1 : 0
        if (ra !== rb) return rb - ra
        var sa = launcher.frecencyScore(a.id)
        var sb = launcher.frecencyScore(b.id)
        if (sb !== sa) return sb - sa
        return launcher.norm(a.name).localeCompare(launcher.norm(b.name))
    }

    function loadApps() {
        var entries = DesktopEntries.applications.values || []
        console.log("AppLauncher: loadApps entries=" + entries.length)
        if (entries.length === 0) {
            // DesktopEntries may still be scanning at startup. Retry instead of
            // leaving the launcher permanently empty.
            if (launcher.appLoadRetries < 40 && appsRetryTimer)
                appsRetryTimer.start()
            return
        }
        launcher.appLoadRetries = 0
        if (appsRetryTimer) appsRetryTimer.stop()

        var apps = []
        for (let i = 0; i < entries.length; i++) {
            let entry = entries[i]
            if (entry.noDisplay) continue
            let id = (entry.id || "").toLowerCase()
            let name = (entry.name || "").toLowerCase()
            let hidden = false
            for (let j = 0; j < blacklist.length; j++) {
                if (id.indexOf(blacklist[j]) !== -1 || name.indexOf(blacklist[j]) !== -1) { hidden = true; break }
            }
            if (hidden) continue
            apps.push(entry)
        }

        var counts = {}
        for (let k = 0; k < apps.length; k++) {
            let cmd0 = apps[k].command || []
            if (cmd0.length === 0) continue
            let exeName = norm(String(cmd0[0]).split("/").pop().replace(/\.[^.]+$/, ""))
            if (exeName !== "") counts[exeName] = (counts[exeName] || 0) + 1
        }
        launcher.exeCounts = counts

        apps.sort(compareApps)

        allApps = apps
        if (launcher.visible || launcher.mode === "apps" || launcher.mode === "search")
            launcher.filterApps(launcher.searchText || "")
    }

    function scoreApp(entry, query, allowFuzzy) {
        var q = norm(query)
        if (q === "") return 0
        var name = norm(entry.name)
        var s = 0

        if (name === q) s = 1000
        else if (name.indexOf(q) === 0) s = 800
        else {
            let words = name.split(/[ \-_.]+/)
            for (let i = 0; i < words.length; i++) {
                if (words[i] !== "" && words[i].indexOf(q) === 0) { s = 600; break }
            }
            if (s === 0 && name.indexOf(q) !== -1) s = 300
        }

        if (s === 0) {
            let generic = norm(entry.genericName)
            if (generic !== "" && generic.indexOf(q) !== -1) s = 150
        }
        if (s === 0) {
            let kws = entry.keywords || []
            if (typeof kws === "string") kws = [kws]
            outer:
            for (let k = 0; k < kws.length; k++) {
                let kwWords = norm(kws[k]).split(/[ \-_.]+/)
                for (let w = 0; w < kwWords.length; w++) {
                    if (kwWords[w] !== "" && kwWords[w].indexOf(q) === 0) { s = 100; break outer }
                }
            }
        }

        if (s === 0 && allowFuzzy === true && q.length >= 3) {
            let minBlock = Math.ceil(q.length * 0.8)
            let bestBlock = 0
            for (let start = 0; start <= q.length - minBlock; start++) {
                for (let end = q.length; end >= start + minBlock; end--) {
                    let sub = q.substring(start, end)
                    if (name.indexOf(sub) !== -1) {
                        let len = end - start
                        if (len > bestBlock) bestBlock = len
                        break
                    }
                }
            }
            if (bestBlock >= minBlock) s = Math.round(50 * (bestBlock / q.length))
        }

        if (s === 0) return 0
        s += Math.max(0, 30 - name.length)
        s += Math.min(50, Math.round(launcher.frecencyScore(entry.id) / 4))
        return s
    }

    function appResults(query) {
        var q = norm(query)
        if (q === "") {
            let base = allApps.slice()
            base.sort(compareApps)
            let out0 = []
            for (let i = 0; i < base.length; i++)
                out0.push({ type: "app", app: base[i], badge: launcher.isRunningByUser(base[i]) ? I18n.t("ЗАП", "REC") : "" })
            return out0
        }
        var scored = []
        for (let i = 0; i < allApps.length; i++) {
            let s = scoreApp(allApps[i], q, false)
            if (s > 0) {
                if (launcher.isRunningByUser(allApps[i])) s += 120
                scored.push({ app: allApps[i], score: s })
            }
        }
        if (scored.length === 0) {
            for (let f = 0; f < allApps.length; f++) {
                let fs = scoreApp(allApps[f], q, true)
                if (fs > 0) {
                    if (launcher.isRunningByUser(allApps[f])) fs += 120
                    scored.push({ app: allApps[f], score: fs })
                }
            }
        }
        scored.sort(function(a, b) {
            if (b.score !== a.score) return b.score - a.score
            return launcher.compareApps(a.app, b.app)
        })
        var out = []
        for (let j = 0; j < scored.length && j < launcher.maxSearchResults; j++)
            out.push({ type: "app", app: scored[j].app, badge: launcher.isRunningByUser(scored[j].app) ? I18n.t("ЗАП", "REC") : "" })
        return out
    }

    function shellQuote(s) { s = String(s === undefined || s === null ? "" : s); return "'" + s.replace(/'/g, "'\\''") + "'" }

    readonly property var unitTable: ({
        "мм": ["len", 0.001], "mm": ["len", 0.001],
        "см": ["len", 0.01], "cm": ["len", 0.01],
        "дм": ["len", 0.1], "dm": ["len", 0.1],
        "м": ["len", 1], "m": ["len", 1], "метр": ["len", 1], "метра": ["len", 1], "метров": ["len", 1],
        "км": ["len", 1000], "km": ["len", 1000], "километр": ["len", 1000], "километров": ["len", 1000],
        "дюйм": ["len", 0.0254], "дюйма": ["len", 0.0254], "дюймов": ["len", 0.0254], "in": ["len", 0.0254], "inch": ["len", 0.0254],
        "фут": ["len", 0.3048], "фута": ["len", 0.3048], "футов": ["len", 0.3048], "ft": ["len", 0.3048], "foot": ["len", 0.3048],
        "ярд": ["len", 0.9144], "ярда": ["len", 0.9144], "ярдов": ["len", 0.9144], "yd": ["len", 0.9144],
        "миля": ["len", 1609.344], "мили": ["len", 1609.344], "миль": ["len", 1609.344], "mi": ["len", 1609.344], "mile": ["len", 1609.344],
        "мг": ["mass", 0.000001], "mg": ["mass", 0.000001],
        "г": ["mass", 0.001], "g": ["mass", 0.001], "грамм": ["mass", 0.001], "грамма": ["mass", 0.001], "граммов": ["mass", 0.001],
        "кг": ["mass", 1], "kg": ["mass", 1], "килограмм": ["mass", 1], "килограмма": ["mass", 1], "килограммов": ["mass", 1],
        "т": ["mass", 1000], "тонна": ["mass", 1000], "тонн": ["mass", 1000], "ton": ["mass", 1000],
        "фунт": ["mass", 0.45359237], "фунта": ["mass", 0.45359237], "фунтов": ["mass", 0.45359237], "фунты": ["mass", 0.45359237], "lb": ["mass", 0.45359237], "lbs": ["mass", 0.45359237],
        "унция": ["mass", 0.028349523125], "унции": ["mass", 0.028349523125], "oz": ["mass", 0.028349523125],
        "c": ["temp", 0], "°c": ["temp", 0], "цельсий": ["temp", 0], "цельсия": ["temp", 0], "celsius": ["temp", 0],
        "f": ["temp", 0], "°f": ["temp", 0], "фаренгейт": ["temp", 0], "фаренгейта": ["temp", 0], "fahrenheit": ["temp", 0],
        "k": ["temp", 0], "°k": ["temp", 0], "кельвин": ["temp", 0], "кельвина": ["temp", 0], "kelvin": ["temp", 0],
        "м/с": ["speed", 1], "m/s": ["speed", 1],
        "км/ч": ["speed", 0.2777777778], "km/h": ["speed", 0.2777777778], "kmh": ["speed", 0.2777777778], "kph": ["speed", 0.2777777778],
        "миль/ч": ["speed", 0.44704], "mph": ["speed", 0.44704],
        "узел": ["speed", 0.5144444444], "узла": ["speed", 0.5144444444], "узлов": ["speed", 0.5144444444], "уз": ["speed", 0.5144444444], "knots": ["speed", 0.5144444444], "kn": ["speed", 0.5144444444],
        "б": ["data", 1], "байт": ["data", 1], "байта": ["data", 1], "байтов": ["data", 1], "byte": ["data", 1], "bytes": ["data", 1],
        "кб": ["data", 1000], "kb": ["data", 1000],
        "мб": ["data", 1000000], "mb": ["data", 1000000],
        "гб": ["data", 1000000000], "gb": ["data", 1000000000],
        "тб": ["data", 1000000000000], "tb": ["data", 1000000000000],
        "киб": ["data", 1024], "kib": ["data", 1024],
        "миб": ["data", 1048576], "mib": ["data", 1048576],
        "гиб": ["data", 1073741824], "gib": ["data", 1073741824],
        "тиб": ["data", 1099511627776], "tib": ["data", 1099511627776],
        "с": ["time", 1], "сек": ["time", 1], "секунда": ["time", 1], "секунд": ["time", 1], "s": ["time", 1], "sec": ["time", 1],
        "мин": ["time", 60], "минута": ["time", 60], "минут": ["time", 60], "min": ["time", 60],
        "ч": ["time", 3600], "час": ["time", 3600], "часа": ["time", 3600], "часов": ["time", 3600], "h": ["time", 3600],
        "сутки": ["time", 86400], "день": ["time", 86400], "дня": ["time", 86400], "дней": ["time", 86400], "дни": ["time", 86400], "d": ["time", 86400],
        "мл": ["volume", 0.001], "ml": ["volume", 0.001],
        "л": ["volume", 1], "l": ["volume", 1], "литр": ["volume", 1], "литра": ["volume", 1], "литров": ["volume", 1],
        "галлон": ["volume", 3.785411784], "галлона": ["volume", 3.785411784], "галлонов": ["volume", 3.785411784], "gal": ["volume", 3.785411784]
    })

    function formatNumber(v) {
        if (!isFinite(v)) return ""
        var a = Math.abs(v)
        if (a !== 0 && (a < 0.000001 || a >= 1000000000000)) return v.toExponential(6)
        return String(parseFloat(v.toFixed(6)))
    }

    function tempToC(v, u) {
        if (u === "f" || u === "°f" || u === "фаренгейт" || u === "фаренгейта" || u === "fahrenheit") return (v - 32) * 5 / 9
        if (u === "k" || u === "°k" || u === "кельвин" || u === "кельвина" || u === "kelvin") return v - 273.15
        return v
    }

    function tempFromC(c, u) {
        if (u === "f" || u === "°f" || u === "фаренгейт" || u === "фаренгейта" || u === "fahrenheit") return c * 9 / 5 + 32
        if (u === "k" || u === "°k" || u === "кельвин" || u === "кельвина" || u === "kelvin") return c + 273.15
        return c
    }

    function lookupUnit(u) {
        var t = launcher.unitTable
        if (t[u]) return t[u]
        var stems = [u.replace(/(ами|ями|ов|ев|ей|ах|ях|ы|и|а|я|у|ю|е|о|ь)$/, "")]
        for (let i = 0; i < stems.length; i++)
            if (stems[i] !== "" && t[stems[i]]) return t[stems[i]]
        return null
    }

    function parseConverter(raw) {
        var s = String(raw || "").trim().toLowerCase().replace(/ё/g, "е")
        var m = s.match(/^([+-]?\d+(?:[.,]\d+)?)\s*([a-zа-я°µμ\/²³]+)\s*(?:в|во|to|->|→|=>)\s*([a-zа-я°µμ\/²³]+)$/)
        if (!m) return null
        var num = parseFloat(m[1].replace(",", "."))
        var u1 = m[2], u2 = m[3]
        var d1 = launcher.lookupUnit(u1), d2 = launcher.lookupUnit(u2)
        if (!d1 || !d2 || d1[0] !== d2[0] || isNaN(num)) return null
        var res
        if (d1[0] === "temp") res = launcher.tempFromC(launcher.tempToC(num, u1), u2)
        else res = num * d1[1] / d2[1]
        if (!isFinite(res)) return null
        var shown = launcher.formatNumber(res)
        return {
            type: "conv", icon: "󰑗",
            title: shown + " " + u2,
            subtitle: String(raw).trim() + " → " + u2,
            value: shown, badge: I18n.t("КОНВ", "CONV")
        }
    }

    function preprocessExpr(expr) {
        var s = String(expr || "").trim()
        s = s.replace(/[×·]/g, "*").replace(/÷/g, "/").replace(/[−–]/g, "-")
        s = s.replace(/(\d),(\d)/g, "$1.$2")
        s = s.replace(/\s*процент(?:ов|а)?\s*/gi, "%")
        s = s.replace(/(\d+(?:\.\d+)?)\s*%\s*(?:от|of)\s*/gi, "($1/100)*")
        s = s.replace(/(\d+(?:\.\d+)?)\s*\+\s*(\d+(?:\.\d+)?)\s*%/g, "($1*(1+$2/100))")
        s = s.replace(/(\d+(?:\.\d+)?)\s*-\s*(\d+(?:\.\d+)?)\s*%/g, "($1*(1-$2/100))")
        s = s.replace(/(\d+(?:\.\d+)?)\s*%/g, "($1/100)")
        return s
    }

    function evalMath(input) {
        var s = String(input || "")
        var pos = 0
        var len = s.length
        function skip() { while (pos < len && /\s/.test(s.charAt(pos))) pos++ }
        function peek() { skip(); return pos < len ? s.charAt(pos) : "" }
        function parseExpr() {
            var v = parseTerm()
            while (true) {
                let c = peek()
                if (c === "+") { pos++; v += parseTerm() }
                else if (c === "-") { pos++; v -= parseTerm() }
                else break
            }
            return v
        }
        function parseTerm() {
            var v = parsePower()
            while (true) {
                let c = peek()
                if (c === "*") { pos++; v *= parsePower() }
                else if (c === "/") { pos++; v /= parsePower() }
                else break
            }
            return v
        }
        function parsePower() {
            var v = parseUnary()
            if (peek() === "^") { pos++; v = Math.pow(v, parsePower()) }
            return v
        }
        function parseUnary() {
            var c = peek()
            if (c === "+") { pos++; return parseUnary() }
            if (c === "-") { pos++; return -parseUnary() }
            return parsePrimary()
        }
        function parsePrimary() {
            var c = peek()
            if (c === "(") {
                pos++
                let v = parseExpr()
                if (peek() !== ")") return NaN
                pos++
                return v
            }
            if (/[0-9.]/.test(c)) {
                let m = s.substring(pos).match(/^(?:\d+(?:\.\d*)?|\.\d+)/)
                if (!m) return NaN
                pos += m[0].length
                return parseFloat(m[0])
            }
            if (/[a-zA-Z]/.test(c)) {
                let mi = s.substring(pos).match(/^[a-zA-Z]+/)
                let name = mi[0].toLowerCase()
                pos += mi[0].length
                if (name === "pi") return Math.PI
                if (name === "e") return Math.E
                if (peek() !== "(") return NaN
                pos++
                let arg = parseExpr()
                if (peek() !== ")") return NaN
                pos++
                if (name === "sqrt") return Math.sqrt(arg)
                if (name === "sin") return Math.sin(arg)
                if (name === "cos") return Math.cos(arg)
                if (name === "tan") return Math.tan(arg)
                if (name === "ln" || name === "log") return Math.log(arg)
                if (name === "lg") return Math.log10 ? Math.log10(arg) : Math.log(arg) / Math.LN10
                if (name === "abs") return Math.abs(arg)
                if (name === "round") return Math.round(arg)
                if (name === "floor") return Math.floor(arg)
                if (name === "ceil") return Math.ceil(arg)
                return NaN
            }
            return NaN
        }
        var result = parseExpr()
        skip()
        if (pos < len || !isFinite(result)) return NaN
        return result
    }

    function computeCalc(raw, allowPlain) {
        var conv = launcher.parseConverter(raw)
        if (conv) return conv
        var orig = String(raw || "").trim()
        if (orig === "") return null
        var s = launcher.preprocessExpr(orig)
        if (!/\d/.test(s)) return null
        if (!allowPlain && !/[+\-*\/^()%]|sqrt|sin|cos|tan|ln|lg|abs|round|floor|ceil|pi/.test(s)) return null
        if (!/^[0-9\s.,+\-*\/^()%a-zA-Z]+$/.test(s)) return null
        var v = launcher.evalMath(s)
        if (!isFinite(v)) return null
        var shown = launcher.formatNumber(v)
        return {
            type: "calc", icon: "󰃬", title: shown,
            subtitle: orig + I18n.t(" • Enter копировать", " • Enter to copy"),
            value: shown, badge: I18n.t("КАЛЬК", "CALC")
        }
    }

    function clipPreview(text) {
        return String(text || "").replace(/\s+/g, " ").trim()
    }

    function tokenMatch(hay, tokens) {
        for (let i = 0; i < tokens.length; i++)
            if (tokens[i] !== "" && hay.indexOf(tokens[i]) === -1) return false
        return true
    }

    function windowResults(query) {
        var q = launcher.norm(query)
        if (q === "") return []
        var tokens = q.split(/\s+/)
        var scored = []
        for (let i = 0; i < launcher.niriWindows.length; i++) {
            let w = launcher.niriWindows[i]
            let title = launcher.norm(w.title)
            let app = launcher.norm(w.appId)
            let hay = (title + " " + app)
            if (!launcher.tokenMatch(hay, tokens)) continue
            let s = 0
            if (title === q) s = 1000
            else if (title.indexOf(q) === 0) s = 800
            else if (app.indexOf(q) === 0) s = 700
            else if (title.indexOf(q) !== -1) s = 500
            else s = 300
            if (w.focused) s += 20
            scored.push({ w: w, score: s })
        }
        scored.sort(function(a, b) { return b.score - a.score })
        var out = []
        for (let j = 0; j < scored.length && j < 5; j++) {
            let win = scored[j].w
            out.push({
                type: "window", icon: "󰖯", badge: I18n.t("ОКНО", "WINDOW"),
                title: win.title || win.appId || I18n.t("Окно", "Window"),
                subtitle: (win.appId || I18n.t("Окно", "Window")) + (win.workspaceId ? I18n.t(" · рабочий стол ", " · workspace ") + win.workspaceId : ""),
                windowId: win.id
            })
        }
        return out
    }

    function clipboardResults(query) {
        var q = launcher.norm(query)
        if (q === "") return []
        var tokens = q.split(/\s+/)
        var out = []
        for (let i = 0; i < launcher.clipboardItems.length; i++) {
            let it = launcher.clipboardItems[i]
            let hay = launcher.norm(it.text)
            if (!launcher.tokenMatch(hay, tokens)) continue
            let preview = launcher.clipPreview(it.text)
            if (preview.length > 120) preview = preview.substring(0, 120) + "…"
            out.push({
                type: "clip", icon: "󰅇", badge: I18n.t("БУФ", "CLIP"),
                title: preview,
                subtitle: I18n.t("Буфер обмена", "Clipboard"),
                clipId: it.id
            })
            if (out.length >= 4) break
        }
        return out
    }

    function settingsResults(query) {
        const matches = SettingsSearch.matches(query, launcher.settingsPages, launcher.settingsIndex)
        const center = I18n.t("Центр управления", "Control Center")
        const badge = I18n.t("НАСТР", "SETTINGS")
        if (!matches.length) return [{
            type: "info", icon: "󰒓", badge: badge,
            title: I18n.t("Нет подходящих настроек", "No matching settings"),
            subtitle: I18n.t("Введите название или оставьте только : для списка страниц",
                              "Enter a name or leave only : to list pages")
        }]
        return matches.map(match => ({
            type: "settings", icon: match.page.childIcon || match.page.icon, badge: badge,
            title: match.page.label, pageId: match.page.id,
            subtitle: match.section ? center + "  ›  " + match.section : center
        }))
    }

    function filterApps(raw) {
        var query = raw || ""
        searchText = query
        var t = query

        if (t.startsWith(":")) {
            mode = "settings"
            displayItems = launcher.settingsResults(t.substring(1))
            resultsList.currentIndex = 0
            return
        }

        if (t.startsWith(">")) {
            mode = "command"
            let cmd = t.substring(1).trim()
            displayItems = cmd.length === 0
                ? [{ type: "info", icon: "󰆍", title: I18n.t("Команда", "Command"), subtitle: I18n.t("> команда • Enter для запуска", "> command • Enter to run"), badge: I18n.t("КОМ", "CMD") }]
                : [{ type: "command", icon: "󰆍", title: cmd, subtitle: I18n.t("Запустить в shell", "Run in shell"), cmd: cmd, badge: I18n.t("КОМ", "CMD") }]
            resultsList.currentIndex = 0
            return
        }

        if (t.startsWith("=")) {
            mode = "calc"
            let expr = t.substring(1).trim()
            if (expr.length === 0) {
                displayItems = [{ type: "info", icon: "󰃬", title: I18n.t("Калькулятор", "Calculator"), subtitle: "= 2+2 • %, sqrt(), sin()", badge: I18n.t("КАЛЬК", "CALC") }]
            } else {
                let res = launcher.computeCalc(expr, true)
                if (res) displayItems = [res]
                else displayItems = [{ type: "info", icon: "󰃬", title: I18n.t("Ошибка", "Error"), subtitle: expr, badge: I18n.t("КАЛЬК", "CALC") }]
            }
            resultsList.currentIndex = 0
            return
        }

        if (t.startsWith("?")) {
            mode = "web"
            let q = t.substring(1).trim()
            displayItems = q.length === 0
                ? [{ type: "info", icon: "󰜏", title: I18n.t("Поиск в вебе", "Web search"), subtitle: I18n.t("? запрос • откроется в браузере", "? query • opens in browser"), badge: I18n.t("ВЕБ", "WEB") }]
                : [{ type: "web", icon: "󰜏", title: q, subtitle: I18n.t("Искать в DuckDuckGo", "Search DuckDuckGo"), query: q, badge: I18n.t("ВЕБ", "WEB") }]
            resultsList.currentIndex = 0
            return
        }

        if (t.startsWith("/")) {
            mode = "files"
            let fq = t.substring(1).trim()
            if (fq.length === 0) {
                displayItems = [{ type: "info", icon: "󰈞", title: I18n.t("Поиск файлов", "File search"), subtitle: I18n.t("/ имя или часть пути", "/ name or partial path"), badge: I18n.t("ФАЙЛ", "FILE") }]
                resultsList.currentIndex = 0
                return
            }
            displayItems = [{ type: "info", icon: "󰈞", title: I18n.t("Поиск файлов...", "Searching files…"), subtitle: fq, badge: I18n.t("ФАЙЛ", "FILE") }]
            fileProc.query = fq
            let qEsc = shellQuote(fq)
            fileProc.command = ["bash", "-lc",
                "q=" + qEsc + "; " +
                "if command -v fd >/dev/null 2>&1; then fd -H -i -t f --max-results 8 -- \"$q\" \"$HOME\" 2>/dev/null; " +
                "else find \"$HOME\" -type f -iname \"*$q*\" 2>/dev/null | head -n 8; fi"]
            fileProc.running = true
            resultsList.currentIndex = 0
            return
        }

        mode = "search"
        if (query.trim() === "") {
            let baseApps = appResults("")
            displayItems = baseApps.slice(0, launcher.maxSearchResults)
            resultsList.currentIndex = 0
            return
        }

        var combined = []
        var wins = windowResults(query)
        for (let wi = 0; wi < wins.length; wi++) combined.push(wins[wi])

        var apps = appResults(query)
        for (let ai = 0; ai < apps.length && ai < 8; ai++) combined.push(apps[ai])

        var calcItem = computeCalc(query, false)
        if (calcItem) combined.push(calcItem)

        var clips = clipboardResults(query)
        for (let ci = 0; ci < clips.length; ci++) combined.push(clips[ci])

        displayItems = combined.slice(0, launcher.maxSearchResults)
        resultsList.currentIndex = 0
    }

    function launchItem(item) {
        if (!item) return
        if (item.type === "settings") {
            launcher.settingsRequested(item.pageId)
            return
        }
        if (item.type === "app") {
            recordLaunch(item.app.id || "")
            try { item.app.execute() } catch (e) {}
            postLaunchRefreshTimer.start()
            launcher.visible = false
            return
        }
        if (item.type === "command") {
            Quickshell.execDetached(["bash", "-lc", item.cmd])
            launcher.visible = false
            return
        }
        if (item.type === "calc" || item.type === "conv") {
            if (item.value && item.value !== "" && item.value !== "__ERR__") {
                copyProc.command = ["bash", "-lc", "printf '%s' " + shellQuote(item.value) + " | wl-copy 2>/dev/null || true"]
                copyProc.running = true
            }
            launcher.visible = false
            return
        }
        if (item.type === "window") {
            focusWindowProc.command = ["niri", "msg", "action", "focus-window", "--id", String(item.windowId)]
            focusWindowProc.running = true
            launcher.visible = false
            return
        }
        if (item.type === "clip") {
            let clipId = String(item.clipId === undefined ? "" : item.clipId).replace(/[^0-9]/g, "")
            if (clipId !== "") {
                clipCopyProc.command = ["bash", "-c", "setsid -f nohup sh -c 'cliphist decode " + clipId + " | wl-copy' >/dev/null 2>&1"]
                clipCopyProc.running = true
            }
            launcher.visible = false
            return
        }
        if (item.type === "web") {
            let url = "https://duckduckgo.com/?q=" + encodeURIComponent(item.query || "")
            Quickshell.execDetached(["xdg-open", url])
            launcher.visible = false
            return
        }
        if (item.type === "file") {
            Quickshell.execDetached(["xdg-open", item.path])
            launcher.visible = false
            return
        }
    }

    Process {
        id: focusWindowProc
        command: ["true"]
        running: false
    }

    Process {
        id: clipCopyProc
        command: ["true"]
        running: false
    }

    function loadClipboard() {
        clipListProc.running = false
        clipListProc.running = true
    }

    Process {
        id: clipListProc
        command: ["bash", "-c", "cliphist list 2>/dev/null | head -n 80"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = (this.text || "").split("\n")
                var out = []
                for (let i = 0; i < lines.length; i++) {
                    let line = lines[i]
                    if (line === "") continue
                    let tab = line.indexOf("\t")
                    if (tab === -1) continue
                    let id = line.substring(0, tab).trim()
                    let text = line.substring(tab + 1)
                    if (id === "" || text === "") continue
                    if (text.indexOf("[[ binary data") === 0) continue
                    out.push({ id: id, text: text })
                }
                launcher.clipboardItems = out
                if (launcher.visible && (launcher.mode === "search" || launcher.mode === "apps"))
                    launcher.filterApps(launcher.searchText || "")
            }
        }
    }

    Process {
        id: fileProc
        property string query: ""
        command: ["bash", "-c", "true"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (launcher.mode !== "files") return
                var lines = (this.text || "").trim().split("\n")
                var out = []
                for (let i = 0; i < lines.length; i++) {
                    let p = (lines[i] || "").trim()
                    if (p === "") continue
                    let parts = p.split("/")
                    let name = parts[parts.length - 1] || p
                    out.push({ type: "file", icon: "󰈔", title: name, subtitle: p, path: p, badge: I18n.t("ФАЙЛ", "FILE") })
                }
                if (out.length === 0) out.push({ type: "info", icon: "󰈞", title: I18n.t("Ничего не найдено", "No results"), subtitle: fileProc.query, badge: I18n.t("ФАЙЛ", "FILE") })
                launcher.displayItems = out
                resultsList.currentIndex = 0
            }
        }
    }

    Process { id: copyProc; command: ["bash", "-c", "true"]; running: false }

    MouseArea { anchors.fill: parent; onClicked: launcher.visible = false }

    Item {
        id: launcherBox
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: Math.min(600, parent.width - 80)
        height: launcher.visible ? 320 : 0
        anchors.bottomMargin: launcher.visible ? 10 : -height - 20

        Behavior on height { NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
        Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

        GlassSurface {
            anchors.fill: parent
            radius: 14
            base: Theme.glassPanel
            edge: Theme.glassBorderStrong
            highlight: true
            opacity: launcher.visible ? 1 : 0
            scale: launcher.visible ? 1 : 0.985
            transformOrigin: Item.Bottom
            animateColor: true

            Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }
            Behavior on scale { enabled: Theme.motionEnabled && launcher.visible; SpringAnimation { spring: 4; damping: 0.35; epsilon: 0.0005 } }

            MouseArea { anchors.fill: parent; onClicked: {} }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 5
                z: 1

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: 9
                    color: Theme.glassCard
                    border.color: Theme.glassBorder
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                    TextField {
                        id: searchField
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        placeholderText: I18n.t("Поиск  ·  : настройки  ·  = кальк.  ·  > ком.  ·  ? веб  ·  / файлы",
                                                "Search  ·  : settings  ·  = calc  ·  > cmd  ·  ? web  ·  / files")
                        placeholderTextColor: Theme.fgMuted
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((12) * FontConfig.scale)
                        background: null
                        focus: true
                        selectByMouse: true

                        onTextChanged: {
                            launcher.searchText = text
                            launcher.filterApps(text)
                        }

                        Keys.onPressed: function(event) {
                            if (event.key === Qt.Key_Down) {
                                resultsList.incrementCurrentIndex(); event.accepted = true
                            } else if (event.key === Qt.Key_Up) {
                                resultsList.decrementCurrentIndex(); event.accepted = true
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                if (resultsList.currentIndex >= 0 && resultsList.currentIndex < launcher.displayItems.length)
                                    launcher.launchItem(launcher.displayItems[resultsList.currentIndex])
                                event.accepted = true
                            } else if (event.key === Qt.Key_Escape) {
                                launcher.visible = false
                                event.accepted = true
                            }
                        }
                    }
                }

                ListView {
                    id: resultsList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 2
                    model: launcher.displayItems
                    currentIndex: 0

                    delegate: Rectangle {
                        id: resultItem
                        required property var modelData
                        required property int index

                        width: resultsList.width
                        height: 34
                        radius: 8
                        color: index === resultsList.currentIndex ? Theme.emphasis(true, false, false) : (hoverItem.containsMouse ? Theme.glassCardHover : "transparent")
                        border.color: index === resultsList.currentIndex ? Theme.accent : "transparent"
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                        Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                        property bool isApp: modelData.type === "app" && modelData.app
                        property string iconName: isApp ? String(modelData.app.icon || "") : ""
                        property string iconSource: {
                            if (!isApp || iconName === "") return ""
                            if (iconName.indexOf("/") !== -1 || iconName.indexOf("file://") === 0)
                                return iconName.indexOf("file://") === 0 ? iconName : ("file://" + iconName)
                            return Quickshell.iconPath(iconName, "application-x-executable")
                        }
                        property string glyph: {
                            if (!isApp && modelData.icon) return modelData.icon
                            if (isApp) return "󰣆"
                            return "󰘔"
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8

                            Item {
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                Layout.alignment: Qt.AlignVCenter
                                IconImage {
                                    id: appIcon
                                    anchors.fill: parent
                                    source: resultItem.iconSource
                                    visible: resultItem.iconSource !== "" && status !== Image.Error
                                    asynchronous: true
                                    mipmap: true
                                    smooth: true
                                }
                                Text {
                                    anchors.centerIn: parent
                                    visible: resultItem.iconSource === "" || appIcon.status === Image.Error
                                    text: resultItem.glyph
                                    color: resultItem.index === resultsList.currentIndex ? Theme.accentInk : Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((14) * FontConfig.scale)}
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 0

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text {
                                        Layout.fillWidth: true
                                        text: resultItem.isApp ? (resultItem.modelData.app.name || "") : (resultItem.modelData.title || "")
                                        color: resultItem.index === resultsList.currentIndex ? Theme.accentInk : Theme.fg
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round((12) * FontConfig.scale)
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }
                                    Rectangle {
                                        visible: !!resultItem.modelData.badge
                                        radius: 5
                                        color: resultItem.index === resultsList.currentIndex ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.18) : Theme.chipFillHover
                                        border.color: resultItem.index === resultsList.currentIndex ? "transparent" : Theme.glassBorder
                                        implicitWidth: badgeText.implicitWidth + 8
                                        implicitHeight: 16
                                        Text {
                                            id: badgeText
                                            anchors.centerIn: parent
                                            text: resultItem.modelData.badge || ""
                                            color: resultItem.index === resultsList.currentIndex ? Theme.accentInk : Theme.fgMuted
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((8) * FontConfig.scale)
                                            font.bold: true
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    text: resultItem.isApp ? (resultItem.modelData.app.genericName || resultItem.modelData.app.comment || "") : (resultItem.modelData.subtitle || "")
                                    color: resultItem.index === resultsList.currentIndex ? Theme.accentInk : Theme.fgMuted
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((9) * FontConfig.scale)
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        MouseArea {
                            id: hoverItem
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: launcher.launchItem(resultItem.modelData)
                        }
                    }
                }
            }
        }
    }

    onVisibleChanged: {
        if (visible) {
            mode = "apps"
            searchField.text = ""
            launcher.filterApps("")
            resultsList.currentIndex = 0
            searchField.forceActiveFocus()
            loadUsage()
            refreshRunningApps()
            loadClipboard()
        } else {
            mode = "apps"
        }
    }
}
