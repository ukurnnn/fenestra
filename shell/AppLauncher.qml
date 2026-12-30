pragma ComponentBehavior: Bound
import QtQuick
import "Clipboard.js" as Clipboard
import "LauncherModel.js" as Model
import "LauncherMath.js" as Calc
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
    // Logical visibility is the launcher IPC state. Keep the final native
    // frames mapped while releasing input and keyboard focus immediately.
    property bool opened: false
    visible: opened || reveal.progress > 0
    contentItem.enabled: opened
    mask: Region { item: launcher.opened ? launcherSurface : null; radius: launcherSurface.radius }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    // Dropping to OnDemand can send the next keystroke to the client
    // underneath on Hyprland. The pointer mask stays local to the panel.
    WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    NativePanelBackdrop {
        id: nativeBackdrop
        host: launcher
        target: launcherSurface
        cornerRadius: launcherSurface.radius
        presenting: reveal.progress > 0
    }
    BackgroundEffect.blurRegion: Region {
        Region { item: launcher.visible && Theme.glassEnabled && Theme.glassBlur && !nativeBackdrop.layerRequested && reveal.progress > 0 ? launcherSurface : null; radius: Theme.popupRadius }
    }

    property var allApps: []
    property var displayItems: []
    property var directories: []
    property bool includeClips: false
    property bool clipsLoaded: false
    property var files: []
    property string filesFor: ""
    readonly property string fileQuery: mode === "files" ? searchText.substring(1).trim()
        : mode === "search" && searchText.trim().length >= 3 ? searchText.trim() : ""
    FileView {
        id: permissions
        // Local grants deliberately live outside distributable presets.
        path: launcher.configHome + "/fenestra-launcher.json"
        atomicWrites: true
        printErrors: false
        preload: true
        onLoaded: {
            try {
                const data = JSON.parse(text())
                launcher.directories = Array.isArray(data.directories)
                    ? data.directories.filter(d => typeof d === "string" && d.startsWith("/") && d !== "/").slice(0,16) : []
                launcher.includeClips = data.clipboard === true
            } catch (_) { launcher.directories = []; launcher.includeClips = false }
        }
        onSaveFailed: launcher.displayItems = [{type:"info", title:I18n.t("Не удалось сохранить доступ", "Could not save search permissions")}]
    }
    function savePermissions() {
        permissions.setText(JSON.stringify({directories, clipboard:includeClips}) + "\n")
        filesFor = ""
        files = []
        searchField.text = "/"
        filterApps("/")
    }
    Process {
        id: checkDirectory
        property string path
        onExited: (code, status) => {
            if (!launcher.opened || launcher.searchText !== "/+ " + path) return
            if (code || status) {
                launcher.displayItems = [{type:"info", title:I18n.t("Укажите существующую папку без символьных ссылок", "Use an existing folder without symlinks"), subtitle:path}]
                return
            }
            launcher.directories = launcher.directories.concat([path])
            launcher.savePermissions()
        }
    }
    property string searchText: ""
    property int maxSearchResults: 12
    property string mode: "apps"
    property var usageTimestamps: ({})
    // Use the compositor service already shared with the Overview, never poll a second copy.
    readonly property var sessionWindows: opened ? CompositorService.windows : []
    readonly property var runningApps: Model.runningIds(sessionWindows)
    property var extensionService: null
    property int viewRevision: 0
    Connections {
        target: launcher.extensionService
        function onLauncherAliasesChanged() { launcher.queueRefresh() }
    }
    Connections {
        target: CompositorService
        function onWindowsChanged() { launcher.queueRefresh() }
        function onAllWorkspacesChanged() { launcher.queueRefresh() }
    }
    function queueRefresh() {
        if (modelRefresh && opened && ["apps","search","windows","command","settings"].includes(mode))
            modelRefresh.restart()
    }
    Timer { id: modelRefresh; interval: 0; onTriggered: launcher.refreshSelection() }
    function refreshSelection() {
        if (!opened || !["apps","search","windows","command","settings"].includes(mode)) return
        const index = resultsList.currentIndex
        const key = Model.key(displayItems[index])
        const hadActions = displayItems.some(row => row.type !== "info")
        filterApps(searchText)
        if (key) resultsList.currentIndex = displayItems.findIndex(item => Model.key(item) === key)
        else if (index < 0 && hadActions) resultsList.currentIndex = -1
    }
    property var clipboardItems: []
    property bool clipboardFailed: false
    property var settingsPages: []
    property var settingsIndex: []
    signal settingsRequested(string page)
    signal wallpaperRequested()
    onSettingsPagesChanged: queueRefresh()
    onSettingsIndexChanged: queueRefresh()

    readonly property string repoDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, ""))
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
    }

    property int appLoadRetries: 0

    Timer {
        id: appsRetryTimer
        interval: 500
        // loadApps schedules the next attempt only while the startup budget lasts.
        repeat: false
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
    // Track edits to properties of existing entries as well as added/removed
    // IDs. This uses the native watched model; no filesystem polling timer.
    readonly property var catalogFingerprint: (DesktopEntries.applications.values || []).map(e =>
        [e.id, e.name, e.noDisplay, e.execString, e.workingDirectory])
    onCatalogFingerprintChanged: if (appsRetryTimer) loadApps()
    property var catalogCandidates: []
    property var confirmedDesktopIds: []
    property var invalidDesktopIds: ({})
    property int catalogRevision: 0

    // One debounced, batched, read-only check after opening or desktop-entry
    // changes. A generation prevents an older result reviving removed apps.
    Timer {
        id: catalogDelay
        interval: 80
        onTriggered: launcher.validateCatalog()
    }
    Timer {
        id: catalogDeadline
        interval: 1800
        onTriggered: {
            // Missing Python or an inaccessible data filesystem must never
            // permanently hide a previously rejected shortcut.
            if (catalogProc.revision === launcher.catalogRevision) {
                launcher.invalidDesktopIds = ({})
                launcher.publishApps()
            }
            if (catalogProc.running) catalogProc.running = false
        }
    }
    Process {
        id: catalogProc
        property int revision: 0
        property string request: ""
        command: ["python3", "-I", "-B", launcher.repoDir + "/tools/launcher_catalog.py"]
        stdinEnabled: true
        stdout: StdioCollector { id: catalogReply }
        onStarted: catalogProc.write(request + "\n")
        onExited: (code, status) => {
            catalogDeadline.stop()
            if (revision !== launcher.catalogRevision) {
                if (launcher.opened) catalogDelay.restart()
                return
            }
            // Failure must not hide otherwise valid entries.
            try {
                if (code !== 0 || status !== 0) throw new Error("catalog unavailable")
                const result = JSON.parse(catalogReply.text)
                if (!Array.isArray(result.known) || !result.invalid || Array.isArray(result.invalid))
                    throw new Error("invalid catalog result")
                launcher.confirmedDesktopIds = result.known
                launcher.invalidDesktopIds = result.invalid
            } catch (_) {
                launcher.invalidDesktopIds = ({})
            }
            launcher.publishApps()
        }
    }
    function validateCatalog() {
        if (!opened || !catalogCandidates.length || catalogProc.running) return
        catalogProc.request = JSON.stringify({
            entries: catalogCandidates.map(e => ({id: String(e.id || ""), command: Array.from(e.command || [])})),
            known: confirmedDesktopIds
        })
        catalogProc.revision = catalogRevision
        catalogDeadline.restart()
        catalogProc.running = true
    }

    property var exeCounts: ({})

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

    function loadUsage() {
        if (opened) loadApps()
        usageFileView.reload()
    }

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
        if (!Array.isArray(stamps) || stamps.length === 0) return 0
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
        var newTimestamps = Object.assign(Object.create(null), usageTimestamps)
        var stamps = Array.isArray(newTimestamps[id]) ? newTimestamps[id].slice() : []
        stamps = stamps.filter(function(ts) { return ts >= cutoff })
        stamps.push(now)
        newTimestamps[id] = stamps
        usageTimestamps = newTimestamps
        saveUsage()
    }

    function norm(s) { return Model.normalize(s) }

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
        if (entries.length === 0) {
            // DesktopEntries may still be scanning at startup. Retry instead of
            // leaving the launcher permanently empty.
            if (launcher.appLoadRetries < 40 && appsRetryTimer)
                appsRetryTimer.start()
            catalogRevision++
            catalogCandidates = []
            publishApps()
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

        catalogRevision++
        catalogCandidates = apps
        publishApps()
        if (opened && catalogDelay) catalogDelay.restart()
    }

    function publishApps() {
        // Cached validation never prevents a newly valid app from returning:
        // opening or entry changes re-check current candidates.
        const apps = catalogCandidates.filter(entry =>
            entry && !Object.prototype.hasOwnProperty.call(invalidDesktopIds, String(entry.id || "")))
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
        launcher.queueRefresh()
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

        if (s === 0 && norm(entry.id).replace(/\.desktop$/, "") === q) s = 960
        if (s === 0 && q.includes(" ") && Model.termsMatch(name, q)) s = 400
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

        if (s === 0 && allowFuzzy === true && q.length >= 3 && q.length <= 60) {
            s = Model.match(name, q)?.score || 0
        }
        if (s === 0 && allowFuzzy === true && q.length >= 3 && q.length <= 60) {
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
                out0.push({ type: "app", app: base[i], badge: launcher.isRunningByUser(base[i]) ? I18n.t("ЗАП", "RUN") : "" })
            return out0
        }
        var scored = []
        for (let i = 0; i < allApps.length; i++) {
            let s = scoreApp(allApps[i], q, true)
            if (s > 0) {
                if (launcher.isRunningByUser(allApps[i])) s += 35
                scored.push({ app: allApps[i], score: s })
            }
        }
        scored.sort(function(a, b) {
            if (b.score !== a.score) return b.score - a.score
            return launcher.compareApps(a.app, b.app)
        })
        var out = []
        for (let j = 0; j < scored.length && j < launcher.maxSearchResults; j++)
            out.push({ type: "app", app: scored[j].app, score: scored[j].score, badge: launcher.isRunningByUser(scored[j].app) ? I18n.t("ЗАП", "RUN") : "" })
        return out
    }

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
        if (Object.prototype.hasOwnProperty.call(t, u)) return t[u]
        var stems = [u.replace(/(ами|ями|ов|ев|ей|ах|ях|ы|и|а|я|у|ю|е|о|ь)$/, "")]
        for (let i = 0; i < stems.length; i++)
            if (stems[i] && Object.prototype.hasOwnProperty.call(t, stems[i])) return t[stems[i]]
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

    function computeCalc(raw, allowPlain) {
        if (String(raw || "").length > 256) return null
        var conv = launcher.parseConverter(raw)
        if (conv) return conv
        var orig = String(raw || "").trim()
        if (orig === "") return null
        var s = Calc.preprocessExpr(orig)
        if (!/\d|\b(?:pi|e)\b/i.test(s)) return null
        if (!allowPlain && !/[+\-*\/^()%]|sqrt|sin|cos|tan|ln|lg|abs|round|floor|ceil|pi/.test(s)) return null
        if (!/^[0-9\s.,+\-*\/^()%a-zA-Z]+$/.test(s)) return null
        var v = Calc.evalMath(s)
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

    function windowResults(query, limit) {
        return Model.rankWindows(sessionWindows, CompositorService.allWorkspaces, query)
            .slice(0, limit).map(match => ({
                type: "window", icon: "󰖯", badge: I18n.t("ОКНО", "WINDOW"),
                title: match.window.title || match.window.app_id || I18n.t("Окно", "Window"),
                subtitle: (match.window.app_id || "") + (match.workspace
                    ? I18n.t(" · рабочий стол ", " · workspace ") + match.workspace : ""),
                windowId: match.window.id, score: match.score
            }))
    }

    // Only the explicit launcher activation handler can dispatch a catalog action.
    function quickActions(query) {
        const data = [
            ["permissions", "󰈞", I18n.t("Доступ к поиску", "Search permissions"), "folders directories files папки файлы"],
            ["mixedClips", "󰅇", includeClips ? I18n.t("Исключить буфер из общего поиска", "Exclude clipboard from universal search")
                : I18n.t("Включить буфер в общий поиск", "Include clipboard in universal search"), "clipboard буфер"],
            ["windows", "󰖯", I18n.t("Переключиться на окно", "Switch to a window"), "окна windows switch focus"],
            ["clipboard", "󰅇", I18n.t("Найти в истории буфера", "Search clipboard history"), "буфер история clipboard search"],
            ["calc", "󰃬", I18n.t("Открыть калькулятор", "Open calculator"), "вычислить калькулятор calculator"],
            ["dnd", "󰂛", I18n.t("Переключить «Не беспокоить»", "Toggle Do Not Disturb"), "dnd не беспокоить тишина focus"],
            ["wallpaper", "󰸉", I18n.t("Открыть галерею обоев", "Open wallpaper gallery"), "wallpaper wallpapers background gallery обои фон галерея"],
            ["updates", "󰚰", I18n.t("Посмотреть обновления пакетов", "View package updates"), "pacman packages пакеты"],
            ["shellupdates", "󰚰", I18n.t("Посмотреть обновления Fenestra", "View Fenestra updates"), "shell updates обновления оболочки"]
        ]
        return data.filter(a => Model.termsMatch(a[2] + " " + a[3], query)).map(a => ({
            type: "action", icon: a[1], title: a[2], actionId: a[0], badge: I18n.t("ДЕЙСТВ", "ACTION"),
            subtitle: I18n.t("Enter для выбора", "Press Enter to select"),
            score: Model.normalize(a[2]) === Model.normalize(query) ? 940 : 460
        }))
    }

    function extensionResults(query) {
        if (!extensionService) return []
        return (extensionService.launcherAliases || []).filter(alias =>
            Model.termsMatch(alias.title + " " + (alias.keywords || []).join(" "), query)).map(alias => ({
                type: "extension", aliasId: alias.id, title: alias.title,
                icon: "󰒓", badge: I18n.t("ДОП", "EXT"),
                subtitle: alias.extensionName, score: Model.normalize(alias.title) === Model.normalize(query) ? 935 : 360
            }))
    }

    function clipboardResults(query) {
        var out = []
        for (let it of Clipboard.matches(launcher.clipboardItems, query)) {
            if (it.hidden || it.kind === "binary") continue
            let preview = it.kind === "image" ? I18n.t("Изображение", "Image") + " · " + it.format
                + (it.dimensions ? " " + it.dimensions : "") : launcher.clipPreview(it.text)
            if (preview.length > 120) preview = preview.substring(0, 120) + "…"
            out.push({
                type: "clip", icon: it.kind === "image" ? "󰋩" : "󰅇", badge: it.pinned ? "★" : I18n.t("БУФ", "CLIP"),
                title: preview,
                subtitle: I18n.t("Буфер обмена", "Clipboard"),
                clipId: it.id
            })
            if (out.length >= launcher.maxSearchResults) break
        }
        return out
    }

    function settingsResults(query, scoped) {
        const matches = SettingsSearch.matches(query, launcher.settingsPages, launcher.settingsIndex)
        const center = I18n.settingsTitle
        const badge = I18n.t("НАСТР", "SETTINGS")
        if (!matches.length) return !scoped ? [] : [{
            type: "info", icon: "󰒓", badge: badge,
            title: I18n.t("Нет подходящих настроек", "No matching settings"),
            subtitle: I18n.t("Введите название или оставьте только : для списка страниц",
                              "Enter a name or leave only : to list pages")
        }]
        return matches.map(match => ({
            type: "settings", icon: match.page.childIcon || match.page.icon, badge: badge,
            title: match.page.label, pageId: match.page.id, score: ({40: 980, 30: 640, 20: 450, 10: 230})[match.score] || 0,
            subtitle: match.section ? center + "  ›  " + match.section : center
        }))
    }

    function filterApps(raw) {
        var query = raw || ""
        searchText = query
        var t = query

        if (t.startsWith("@")) {
            if (mode !== "clipboard") {
                clipboardFailed = false
                clipListProc.running = true
            }
            mode = "clipboard"
            displayItems = clipboardResults(t.substring(1))
            resultsList.currentIndex = 0
            return
        }
        if (!includeClips || t.trim().length < 3 || /^[#:=/>?]/.test(t)) {
            clipboardItems = []
            clipsLoaded = false
        }

        if (t.startsWith(":")) {
            mode = "settings"
            displayItems = launcher.settingsResults(t.substring(1), true)
            resultsList.currentIndex = 0
            return
        }

        if (t.startsWith("#")) {
            mode = "windows"
            displayItems = launcher.windowResults(t.substring(1), launcher.maxSearchResults)
            resultsList.currentIndex = displayItems.length ? 0 : -1
            return
        }

        if (t.startsWith(">")) {
            mode = "command"
            const term = t.substring(1).trim()
            displayItems = quickActions(term).concat(extensionResults(term)).slice(0, maxSearchResults)
            if (!displayItems.length) displayItems = [{
                type: "info", icon: "󰆍", title: I18n.t("Действие не найдено", "No matching action"),
                subtitle: I18n.t("Введите > для списка. Команды shell здесь не выполняются.",
                                 "Type > for available actions. Shell commands are not executed.")
            }]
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
            if (t.startsWith("/+")) {
                const path = t.slice(3)
                const valid = t.startsWith("/+ /") && path !== "/" && !directories.includes(path) && directories.length < 16
                displayItems = [{type:valid ? "grant" : "info", icon:"󰈞", path:path,
                    title:valid ? I18n.t("Enter — разрешить поиск в папке", "Enter to allow searching this folder") : I18n.t("Укажите абсолютный путь к новой папке", "Enter an absolute path to a new folder"),
                    subtitle:valid ? path : "/+ " + Quickshell.env("HOME") + "/Documents"}]
                resultsList.currentIndex = 0
                return
            }
            if (!fq || !directories.length) {
                displayItems = [{type:"addRoot", icon:"󰈞", title:I18n.t("Добавить папку", "Add search folder"),
                    subtitle:I18n.t("/+ путь · / имя для поиска", "/+ path · / name to search")}].concat(directories.map(path => ({
                        type:"revoke", path, title:path, subtitle:I18n.t("Enter — убрать из поиска", "Enter to remove from search")})))
                resultsList.currentIndex = 0
                return
            }
            displayItems = [{ type: "info", icon: "󰈞", title: I18n.t("Поиск файлов...", "Searching files…"), subtitle: fq, badge: I18n.t("ФАЙЛ", "FILE") }]
            // Debounce keystrokes and never label the output of one search with another query.
            if (filesFor === fq) displayItems = files.length ? files : [{type:"info", title:I18n.t("Нет совпадений в выбранных папках", "No matches in selected folders"), subtitle:fq}]
            else fileDelay.restart()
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

        var combined = windowResults(query, 5).concat(appResults(query))
        if (query.trim().length >= 2)
            combined = combined.concat(settingsResults(query, false), extensionResults(query),
                quickActions(query).map(a => Object.assign({}, a, {score:210})))
        if (fileQuery && directories.length) {
            if (filesFor === fileQuery) combined = combined.concat(files)
            else fileDelay.restart()
        }
        if (includeClips && query.trim().length >= 3) {
            if (!clipsLoaded && !clipListProc.running) clipListProc.running = true
            combined = combined.concat(clipboardResults(query).slice(0,3).map(c => Object.assign({}, c, {score:180})))
        }
        var calcItem = computeCalc(query, false)
        if (calcItem) {
            calcItem.score = 1450
            combined.push(calcItem)
        }
        displayItems = Model.ranked(combined, maxSearchResults)
        resultsList.currentIndex = displayItems.length ? 0 : -1
    }

    function secondary(item) {
        if (item?.type === "app") {
            DockConfig.togglePin(item.app.id, launcher.screen)
            return true
        }
        if (item?.type === "file") {
            Quickshell.execDetached(["wl-copy", "--", item.path])
            launcher.opened = false
            return true
        }
        return false
    }

    function launchItem(item) {
        if (!item) return
        if (item.type === "addRoot") { searchField.text = "/+ "; return }
        if (item.type === "grant" && !checkDirectory.running) {
            checkDirectory.path = item.path
            checkDirectory.command = ["python3", "-IS", repoDir + "/tools/launcher_files.py", "check", item.path]
            checkDirectory.running = true
            return
        }
        if (item.type === "revoke") {
            directories = directories.filter(d => d !== item.path)
            savePermissions()
            return
        }
        if (item.type === "settings") {
            launcher.settingsRequested(item.pageId)
            return
        }
        if (item.type === "app") {
            recordLaunch(item.app.id || "")
            try { item.app.execute() } catch (e) {}
            launcher.opened = false
            return
        }
        if (item.type === "extension") {
            const page = extensionService ? extensionService.pageForAlias(item.aliasId) : ""
            if (page) launcher.settingsRequested(page)
            return
        }
        if (item.type === "action") {
            switch (item.actionId) {
            case "permissions": searchField.text = "/"; break
            case "mixedClips": includeClips = !includeClips; savePermissions(); break
            case "windows": searchField.text = "#"; break
            case "clipboard": searchField.text = "@"; break
            case "calc": searchField.text = "="; break
            case "dnd": NotificationService.toggleDnd(); launcher.opened = false; break
            case "wallpaper": launcher.wallpaperRequested(); break
            case "updates": case "shellupdates": launcher.settingsRequested(item.actionId); break
            }
            return
        }
        if (item.type === "calc" || item.type === "conv") {
            if (item.value && item.value !== "" && item.value !== "__ERR__") {
                Quickshell.execDetached(["wl-copy", "--", String(item.value)])
            }
            launcher.opened = false
            return
        }
        if (item.type === "window") {
            const command = CompositorService.focusWindowCommand(item.windowId)
            if (focusWindowProc.running || !command.length) {
                launcher.queueRefresh()
                return
            }
            focusWindowProc.viewRevision = viewRevision
            focusWindowProc.command = command
            focusWindowProc.running = true
            return
        }
        if (item.type === "clip") {
            const command = Clipboard.copy(item.clipId)
            if (command) Quickshell.execDetached(command)
            launcher.opened = false
            return
        }
        if (item.type === "web") {
            let url = "https://duckduckgo.com/?q=" + encodeURIComponent(item.query || "")
            Quickshell.execDetached(["xdg-open", url])
            launcher.opened = false
            return
        }
        if (item.type === "file") {
            Quickshell.execDetached(["xdg-open", item.path])
            launcher.opened = false
            return
        }
    }

    Process {
        id: focusWindowProc
        property int viewRevision: 0
        onExited: (code, status) => {
            if (launcher.viewRevision !== focusWindowProc.viewRevision || !launcher.opened) return
            if (code === 0) launcher.opened = false
            else launcher.queueRefresh()
        }
    }

    Process {
        id: clipListProc
        command: ["python3", launcher.repoDir + "/tools/clipboard.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!launcher.opened || !(launcher.mode === "clipboard" || (launcher.mode === "search" && launcher.includeClips && launcher.searchText.trim().length >= 3))) return
                const rows = Clipboard.parseRows(this.text)
                launcher.clipboardFailed = rows === null
                launcher.clipboardItems = rows || []
                launcher.clipsLoaded = true
                if (launcher.mode === "clipboard") launcher.filterApps(launcher.searchText)
                else launcher.refreshSelection()
            }
        }
    }

    Timer {
        id: fileDelay
        interval: 190
        onTriggered: {
            const query = launcher.fileQuery
            if (!launcher.opened || !query || query === launcher.filesFor || fileProc.running
                || !launcher.directories.length || launcher.searchText.startsWith("/+")) return
            fileProc.query = query
            fileProc.viewRevision = launcher.viewRevision
            fileProc.roots = JSON.stringify(launcher.directories)
            fileProc.command = ["python3", "-IS", launcher.repoDir + "/tools/launcher_files.py", "search", query].concat(launcher.directories)
            fileProc.running = true
        }
    }

    Process {
        id: fileProc
        property string query
        property string roots
        property int viewRevision: -1
        stdout: StdioCollector { id: fileOutput }
        onExited: (code, status) => {
            if (!launcher.opened) return
            if (viewRevision !== launcher.viewRevision || query !== launcher.fileQuery
                || roots !== JSON.stringify(launcher.directories)) {
                if (launcher.fileQuery) fileDelay.restart()
                return
            }
            launcher.filesFor = query
            try {
                if (code || status) throw new Error()
                launcher.files = JSON.parse(fileOutput.text).map(path => ({
                    type: "file", icon: "󰈔", title: path.split("/").pop(), subtitle: path,
                    path, score: 255, badge: I18n.t("ФАЙЛ", "FILE")
                }))
            } catch (_) {
                launcher.files = launcher.mode === "files" ? [{type:"info", title:I18n.t("Ошибка поиска", "File search failed")}] : []
            }
            if (launcher.mode === "files") launcher.filterApps(launcher.searchText)
            else launcher.refreshSelection()
        }
    }

    PopupReveal {
        id: reveal
        shown: launcher.opened
        animateExit: true
        enterDuration: Theme.materialMotion ? Theme.materialSpatial : Theme.motionLayout
    }

    Item {
        id: launcherBox
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        // Preserve the familiar desktop size; spend scarce width on results,
        // not 40px gutters, on a small display or with large interface text.
        readonly property real sideInset: parent.width >= 680 ? 40 : 12
        width: Math.max(1, Math.min(600 * Theme.popupWidthScale, parent.width - 2 * sideInset))
        // Keep the search field stationary when delayed matches arrive.
        readonly property real limit: Math.max(1, Math.min(320 * Theme.popupWidthScale, parent.height - 20))
        readonly property int rowsShown: Math.min(6, Math.max(2, launcher.displayItems.length))
        height: !launcher.searchText ? limit : Math.min(limit, Math.ceil(
            (72 + rowsShown * 44) * FontConfig.scale))
        anchors.bottomMargin: 10 + limit - height
        transform: Translate {
            y: (1 - reveal.spatialProgress) * Theme.motionIntensity * (Theme.materialActive ? 32 : 20)
        }

        GlassSurface {
            id: launcherSurface
            anchors.fill: parent
            radius: Theme.popupRadius
            base: Theme.glassPanel
            edge: Theme.glassBorderStrong
            highlight: true
            readingSurface: true
            materialKind: "panel"
            compositorGlass: nativeBackdrop.engaged
            opacity: nativeBackdrop.engaged ? 1 : reveal.progress
            contentOpacity: nativeBackdrop.engaged ? reveal.progress : 1
            scale: nativeBackdrop.requested ? 1 : 1 - (Theme.materialActive ? 0.08 : 0.015) * Theme.motionIntensity * (1 - reveal.spatialProgress)
            transformOrigin: Item.Bottom
            animateColor: true

            MouseArea { anchors.fill: parent; onClicked: {} }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Math.round(10 * Math.min(FontConfig.scale, 1.25))
                spacing: 6
                z: 1

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(Math.round(42 * FontConfig.scale), searchField.implicitHeight)
                    radius: Theme.materialActive || Theme.glassEnabled ? height / 2 : 7
                    color: Theme.glassCard
                    border.color: searchField.activeFocus ? Theme.controlFocusInk(color, Theme.fg) : Theme.glassBorder
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                    Text {
                        id: searchGlyph
                        anchors.left: parent.left
                        anchors.leftMargin: Math.round(12 * FontConfig.scale)
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰍉"
                        color: Theme.glassPanelMutedInk
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(17 * FontConfig.scale)
                    }

                    TextField {
                        id: searchField
                        anchors.fill: parent
                        anchors.leftMargin: searchGlyph.x + searchGlyph.width + 6
                        anchors.rightMargin: Math.round(12 * FontConfig.scale)
                        Accessible.name: I18n.t("Поиск в лаунчере", "Launcher search")
                        placeholderText: I18n.t("Приложения, окна и настройки", "Apps, windows and settings")
                        placeholderTextColor: Theme.fgMuted
                        color: Theme.glassPanelInk
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(14 * FontConfig.scale)
                        background: null
                        focus: true
                        selectByMouse: true

                        onTextChanged: {
                            launcher.searchText = text
                            if (launcher.opened) launcher.filterApps(text)
                        }

                        Keys.onPressed: function(event) {
                            if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) {
                                const target = resultsList.currentIndex + (event.key === Qt.Key_PageDown ? 5 : -5)
                                resultsList.currentIndex = Math.min(resultsList.count-1, Math.max(0, target))
                                event.accepted = true
                            } else if (event.key === Qt.Key_Down) {
                                resultsList.incrementCurrentIndex(); event.accepted = true
                            } else if (event.key === Qt.Key_Up) {
                                resultsList.decrementCurrentIndex(); event.accepted = true
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                const item = launcher.displayItems[resultsList.currentIndex]
                                if (!event.isAutoRepeat && item && item.type !== "info") {
                                    if (event.modifiers & Qt.ControlModifier) launcher.secondary(item)
                                    else launcher.launchItem(item)
                                }
                                event.accepted = true
                            } else if (event.key === Qt.Key_Escape) {
                                launcher.opened = false
                                event.accepted = true
                            }
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: launcher.displayItems.length === 0

                    StatusMessage {
                        id: emptyResults
                        anchors.centerIn: parent
                        maxWidth: Math.max(1, parent.width - 16)
                        compact: true
                        kind: launcher.mode === "clipboard" && launcher.clipboardFailed ? "error" : "empty"
                        title: launcher.mode === "clipboard"
                            ? (clipListProc.running ? I18n.t("Читаем буфер обмена…", "Reading clipboard…")
                               : launcher.clipboardFailed ? I18n.t("История буфера недоступна", "Clipboard history unavailable")
                               : I18n.t("Нет подходящих записей буфера", "No matching clipboard entries"))
                            : launcher.mode === "windows" ? I18n.t("Нет подходящих окон", "No matching windows")
                            : I18n.t("Ничего не найдено", "No results")
                        Accessible.role: Accessible.StaticText
                        Accessible.name: title
                    }
                }

                ListView {
                    id: resultsList
                    visible: launcher.displayItems.length > 0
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

                        readonly property bool actionable: modelData.type !== "info"
                        readonly property bool selected: actionable && index === resultsList.currentIndex
                        Accessible.role: actionable ? Accessible.ListItem : Accessible.StaticText
                        Accessible.name: resultTitle.titleText
                        Accessible.description: resultDetail.text
                        Accessible.selectable: actionable
                        Accessible.selected: selected
                        Accessible.onPressAction: if (actionable) launcher.launchItem(modelData)

                        width: resultsList.width
                        height: Math.max(Math.round(40 * FontConfig.scale), resultRow.implicitHeight + 8)
                        radius: Theme.materialActive && resultItem.selected ? height / 2 : Theme.glassEnabled ? Math.min(16, height / 2) : 8
                        Behavior on radius {
                            enabled: Theme.materialMotion && launcher.opened
                            NumberAnimation { duration: Theme.materialFast; easing.type: Easing.OutCubic }
                        }
                        color: resultItem.selected ? Theme.tileSelectedFill : (hoverItem.containsMouse ? Theme.glassCardHover : "transparent")
                        border.color: resultItem.selected && !Theme.materialActive ? (Theme.glassEnabled ? Theme.glassBorderStrong : Theme.accent) : "transparent"
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                        Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                        property bool isApp: modelData.type === "app" && modelData.app
                        property string iconName: isApp ? String(modelData.app.icon || "") : ""
                        property string iconSource: {
                            if (!isApp || iconName === "") return ""
                            if (iconName.indexOf("/") !== -1 || iconName.indexOf("file://") === 0)
                                return iconName.indexOf("file://") === 0 ? iconName : ("file://" + iconName)
                            return Quickshell.iconPath(iconName, true)
                        }
                        property string glyph: {
                            if (!isApp && modelData.icon) return modelData.icon
                            if (isApp) return String(modelData.app.name || "?").charAt(0).toUpperCase()
                            return "󰘔"
                        }

                        RowLayout {
                            id: resultRow
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8

                            Item {
                                Layout.preferredWidth: Math.round(23 * FontConfig.scale)
                                Layout.preferredHeight: Math.round(23 * FontConfig.scale)
                                Layout.alignment: Qt.AlignVCenter
                                IconImage {
                                    id: appIcon
                                    anchors.fill: parent
                                    source: resultItem.iconSource
                                    visible: resultItem.iconSource !== "" && status === Image.Ready
                                    asynchronous: true
                                    mipmap: true
                                    smooth: true
                                }
                                Text {
                                    anchors.centerIn: parent
                                    visible: !appIcon.visible
                                    text: resultItem.glyph
                                    color: resultItem.selected ? Theme.tileSelectedInk : Theme.fg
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
                                        id: resultTitle
                                        Layout.fillWidth: true
                                        textFormat: Text.StyledText
                                        readonly property string titleText: resultItem.isApp ? (resultItem.modelData.app.name || "") : (resultItem.modelData.title || "")
                                        text: Model.marked(titleText, launcher.searchText.replace(/^[#:@>\/=]/, ""))
                                        color: resultItem.selected ? Theme.tileSelectedInk : Theme.fg
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round((12) * FontConfig.scale)
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }
                                    Rectangle {
                                        visible: !!resultItem.modelData.badge
                                        radius: 5
                                        color: resultItem.selected ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.18) : Theme.chipFillHover
                                        border.color: resultItem.selected ? "transparent" : Theme.glassBorder
                                        implicitWidth: badgeText.implicitWidth + 8
                                        implicitHeight: Math.max(16, badgeText.implicitHeight + 2)
                                        Text {
                                            id: badgeText
                                            anchors.centerIn: parent
                                            text: resultItem.modelData.badge || ""
                                            color: resultItem.selected ? Theme.tileSelectedInk : Theme.fgMuted
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((8) * FontConfig.scale)
                                            font.bold: true
                                        }
                                    }
                                }

                                Text {
                                    id: resultDetail
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    textFormat: Text.PlainText
                                    text: resultItem.isApp ? (resultItem.modelData.app.genericName || resultItem.modelData.app.comment || "") : (resultItem.modelData.subtitle || "")
                                    color: resultItem.selected ? Theme.tileSelectedInk : Theme.fgMuted
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round(10 * FontConfig.scale)
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        MouseArea {
                            id: hoverItem
                            anchors.fill: parent
                            enabled: resultItem.actionable
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: e => {
                                if (e.button === Qt.RightButton) launcher.secondary(resultItem.modelData)
                                else launcher.launchItem(resultItem.modelData)
                            }
                        }
                    }
                }

                // Keep every supported prefix discoverable, including file and web
                // search. Unlike a placeholder, the hints wrap on narrow screens.
                Flow {
                    id: prefixHints
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    visible: launcher.searchText === ""
                    spacing: Math.round(8 * FontConfig.scale)
                    Repeater {
                        model: [
                            "@ " + I18n.t("Буфер", "Clipboard"),
                            ": " + I18n.t("Настройки", "Settings"),
                            "# " + I18n.t("Окна", "Windows"),
                            "= " + I18n.t("Кальк.", "Calc"),
                            "> " + I18n.t("Действия", "Actions"),
                            "? " + I18n.t("Веб", "Web"),
                            "/ " + I18n.t("Файлы", "Files")
                        ]
                        delegate: Text {
                            required property string modelData
                            text: modelData
                            color: Theme.readableInk(Theme.fgMuted, Theme.bg)
                            font.family: FontConfig.family
                            font.pixelSize: Math.round(10 * FontConfig.scale)
                        }
                    }
                }
            }
        }
    }

    onOpenedChanged: {
        viewRevision += 1
        if (opened) {
            if (extensionService) extensionService.ensureLoaded()
            mode = "apps"
            searchField.text = ""
            launcher.filterApps("")
            resultsList.currentIndex = 0
            searchField.forceActiveFocus()
            Qt.callLater(() => { if (launcher.opened) searchField.forceActiveFocus() })
            loadUsage()
        } else {
            // Invalidate all asynchronous results as soon as the user closes,
            // not after the last painted frame. Never retain clipboard history
            // merely to animate a closing search.
            modelRefresh.stop()
            catalogDelay.stop()
            catalogRevision++
            if (catalogProc.running) catalogProc.running = false
            fileDelay.stop()
            if (fileProc.running) fileProc.running = false
            if (checkDirectory.running) checkDirectory.running = false
            if (clipListProc.running) clipListProc.running = false
            clipboardItems = []
            clipsLoaded = false
            filesFor = ""
            files = []
            if (mode === "clipboard" || includeClips) {
                displayItems = []
                searchField.text = ""
            }
        }
    }
    onVisibleChanged: if (!visible && !opened) {
        searchField.text = ""
        clipboardItems = []
        displayItems = []
        mode = "apps"
    }
}
