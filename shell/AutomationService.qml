pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "AutomationRules.js" as Rules

// The evaluator only produces ephemeral presentation overlays. Preferences are
// written solely by explicit editor operations, never by a matching trigger.
Item {
    id: root
    visible: false
    width: 0
    height: 0

    readonly property bool forcedOff: Quickshell.env("FENESTRA_NO_AUTOMATION") === "1"
    readonly property string path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/automation.json"
    readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("tools/automation_settings.py")).replace(/^file:\/\//, ""))
    property var config: Rules.empty()
    property bool ready: false
    property bool paused: false // explicit, applies to this shell session
    property string errorCode: ""
    readonly property bool busy: io.running
    readonly property bool writing: io.running && io.operation === "write"
    property bool readPending: false
    signal stored(bool ok)
    readonly property bool running: !forcedOff && ready && config.enabled && !paused
    property bool previewOpen: false
    property string clockValue: ""
    readonly property bool watchesClock: !forcedOff && (previewOpen || (running && config.rules.some(r => r.enabled && r.trigger === "time")))
    function clockStep() {
        if (!watchesClock) { tick.stop(); return }
        const now = new Date()
        clockValue = String(now.getHours()).padStart(2, "0") + ":" + String(now.getMinutes()).padStart(2, "0")
        tick.interval = Math.max(50, 60000 - now.getSeconds() * 1000 - now.getMilliseconds())
        tick.restart()
    }
    Timer { id: tick; onTriggered: root.clockStep() }
    onWatchesClockChanged: clockStep()

    function context() {
        return {app: CompositorService.focusedWindow?.app_id || "",
                workspace: CompositorService.allWorkspaces.find(w => w.is_focused)?.name || "",
                monitors: Quickshell.screens.map(s => s.name), clock: clockValue}
    }
    readonly property string candidate: JSON.stringify(Rules.select(running ? config.rules : [], running ? context() : {}))
    property var settled: ({style: null, motion: null, quiet: null})
    property var ignored: ({style: "", motion: "", quiet: ""})
    readonly property string style: effective("style")?.action || ""
    readonly property bool reduceMotion: !!effective("motion")
    readonly property bool quiet: !!effective("quiet")

    function effective(channel) {
        const rule = settled[channel]
        return running && rule && ignored[channel] !== Rules.signature(rule) ? rule : null
    }
    // A user picking an appearance, motion or DND setting explicitly wins for
    // this matching rule. Other channels and existing focus/schedule policy remain intact.
    function manual(channel) {
        if (!running || !["style", "motion", "quiet"].includes(channel)) return
        const rule = JSON.parse(candidate)[channel] || settled[channel]
        if (rule) {
            ignored = Object.assign({}, ignored, {[channel]: Rules.signature(rule)})
            // Also stop showing a preceding winner during the debounce window.
            settled = Object.assign({}, settled, {[channel]: null})
        }
    }
    function settle() {
        const next = JSON.parse(candidate)
        const block = Object.assign({}, ignored)
        for (const k of ["style", "motion", "quiet"])
            if (!running || Rules.signature(next[k]) !== block[k]) block[k] = ""
        ignored = block
        settled = next
    }
    onRunningChanged: if (!running) {
        debounce.stop()
        ignored = {style: "", motion: "", quiet: ""}
        settled = {style: null, motion: null, quiet: null}
    }
    onCandidateChanged: {
        if (running) debounce.restart()
        else { debounce.stop(); settle() }
    }
    Timer { id: debounce; interval: 300; repeat: false; onTriggered: root.settle() }

    function requestRead() {
        if (forcedOff) return
        if (io.running) { readPending = true; return }
        io.operation = "read"
        io.command = ["python3", "-B", helper, "read"]
        io.running = true
    }
    FileView {
        path: root.forcedOff ? "" : root.path
        watchChanges: !root.forcedOff
        preload: false
        printErrors: false
        onFileChanged: root.requestRead()
    }
    Process {
        id: io
        property string operation
        stdout: StdioCollector { id: result }
        onExited: (code, status) => {
            let response = {error: "io"}
            if (code === 0 && status === 0) {
                try { response = JSON.parse(result.text) } catch (_) {}
            }
            const writing = operation === "write"
            if (response.config) {
                root.config = response.config
                root.ready = true
                root.errorCode = ""
            } else {
                root.errorCode = response.error || "io"
                if (!writing || !["busy", "stale"].includes(root.errorCode)) {
                    root.ready = false
                    root.config = Rules.empty()
                }
            }
            if (writing) root.stored(!!response.config)
            if (root.readPending || (writing && !response.config)) {
                root.readPending = false
                Qt.callLater(root.requestRead)
            }
        }
    }
    Component.onCompleted: if (!forcedOff) requestRead()

    function write(next) {
        if (!ready || forcedOff || busy) return "busy"
        io.operation = "write"
        io.command = ["python3", "-B", helper, "write", JSON.stringify(config), JSON.stringify(next)]
        io.running = true
        return "pending"
    }
    function setEnabled(on) {
        return write(Object.assign({}, config, {enabled: on === true}))
    }
    function saveRule(original, trigger, value, action, enabled) {
        if (!Rules.validValue(trigger, value) || !Rules.actions.includes(action)) return "invalid"
        const list = config.rules.slice()
        const i = original ? list.findIndex(r => r.id === original.id) : -1
        if (original && (i < 0 || !same(list[i], original))) return "stale"
        if (list.some((r, n) => n !== i && r.trigger === trigger && r.value === value && r.action === action)) return "duplicate"
        if (i < 0 && list.length >= Rules.limit) return "limit"
        const row = {id: original?.id || ("r" + Date.now().toString(36) + Math.random().toString(36).slice(2, 8)),
                     enabled: enabled === true, trigger: trigger, value: value, action: action}
        if (i < 0) list.push(row)
        else list[i] = row
        return write(Object.assign({}, config, {rules: list}))
    }
    function same(a, b) { return Rules.signature(a) === Rules.signature(b) && a.enabled === b.enabled }
    function change(original, op) {
        if (!original) return "stale"
        const list = config.rules.slice()
        const i = list.findIndex(r => r.id === original.id)
        if (i < 0 || !same(list[i], original)) return "stale"
        if (op === "remove") list.splice(i, 1)
        else if (op === "toggle") list[i] = Object.assign({}, list[i], {enabled: !list[i].enabled})
        else {
            const j = i + (op === "up" ? -1 : op === "down" ? 1 : 0)
            if (j === i || j < 0 || j >= list.length) return "invalid"
            const [r] = list.splice(i, 1)
            list.splice(j, 0, r)
        }
        return write(Object.assign({}, config, {rules: list}))
    }
}
