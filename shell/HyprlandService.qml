pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "CompositorEnvironment.js" as Env
import "CompositorSnapshot.js" as Snapshot

Item {
    id: root
    readonly property bool enabledSession: Env.select(Quickshell.env("XDG_CURRENT_DESKTOP"), Quickshell.env("NIRI_SOCKET"),
                                                      Quickshell.env("XDG_RUNTIME_DIR"), Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")) === "hyprland"
    readonly property string socketPath: enabledSession ? Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/"
            + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/.socket.sock" : ""
    readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("tools/hypr_ipc.py")).replace(/^file:\/\//, ""))
    property var allWorkspaces: []
    property var windows: []
    property var _focusedWindow: null
    readonly property var focusedWindow: _focusedWindow
    property var outputInfo: ({})
    property string outputName: ""
    readonly property var focusedScreen: Quickshell.screens.find(s => s.name === outputName) ?? Quickshell.screens[0] ?? null
    property string layoutLabel: "—"
    property string instance: ""
    readonly property bool streamConnected: instance !== ""
    signal layoutSwitched()

    // Native addresses may exceed JS safe integers and named/special workspace
    // IDs may be negative or absent. Allocate opaque per-lifetime handles;
    // never parse pointers as JS numbers or reuse a handle on reconnect.
    property double _nextId: 1
    property var _spaces: ({})
    property var _windows: ({})
    property int _retry: 250

    function reset() {
        instance = ""
        _spaces = ({})
        _windows = ({})
        allWorkspaces = []
        windows = []
        _focusedWindow = null
        outputInfo = ({})
        outputName = ""
        layoutLabel = "—"
        focusJob.queued = null
        focusJob.active = null
        if (focusJob.running) focusJob.running = false
    }

    function accept(view) {
        if (!view || !view.instance || !Array.isArray(view.spaces) || !Array.isArray(view.windows)) return
        if (instance && instance !== view.instance) reset()
        const previousLayout = layoutLabel, initial = !streamConnected
        const spaceIds = Object.create(null), windowIds = Object.create(null)
        const handle = (old, next, key) => {
            const id = old[key] || _nextId++
            next[key] = id
            return id
        }
        let maxIndex = 0
        const list = view.spaces.slice().sort((a, b) => {
            const ai = typeof a.ref === "number" && a.ref > 0 ? a.ref : Infinity
            const bi = typeof b.ref === "number" && b.ref > 0 ? b.ref : Infinity
            return ai === bi ? String(a.name).localeCompare(String(b.name)) : ai - bi
        })
        const spaces = list.map(ws => {
            const idx = typeof ws.ref === "number" && ws.ref > 0 ? ws.ref : maxIndex + 1
            maxIndex = Math.max(maxIndex, idx)
            return Object.assign({}, ws, {id:handle(_spaces, spaceIds, JSON.stringify(ws.ref)), idx:idx})
        })
        const wins = view.windows.map(w => {
            const key = JSON.stringify([w.address, w.pid, w.stableId || ""])
            return Object.assign({}, w, {id:handle(_windows, windowIds, key),
                                         workspace_id:spaceIds[JSON.stringify(w.workspace_ref)] ?? null})
        })
        _spaces = spaceIds; _windows = windowIds
        // Layout-only or title-only events need not invalidate both models.
        if (!Snapshot.same(allWorkspaces, spaces)) allWorkspaces = spaces
        if (!Snapshot.same(windows, wins)) windows = wins
        const focus = wins.find(w => w.is_focused) ?? null
        if (!Snapshot.same(_focusedWindow, focus)) _focusedWindow = focus
        if (view.outputs && !Snapshot.same(outputInfo, view.outputs)) outputInfo = view.outputs
        layoutLabel = view.layout || "—"; outputName = view.output || ""
        instance = view.instance
        _retry = 250
        if (!initial && previousLayout !== "—" && layoutLabel !== "—" && previousLayout !== layoutLabel) layoutSwitched()
    }

    Process {
        id: watch
        command: ["python3", "-B", root.helper, "watch"]
        running: root.enabledSession
        stdout: SplitParser { onRead: line => { try { root.accept(JSON.parse(line)) } catch (_ignored) {} } }
        onExited: {
            root.reset()
            if (root.enabledSession) retry.restart()
        }
    }
    Timer { id: retry; interval: root._retry; onTriggered: { root._retry = Math.min(15000, root._retry * 2); watch.running = true } }

    function command(kind, data) {
        return streamConnected ? ["python3", "-B", helper, kind, instance, JSON.stringify(data)] : []
    }
    function focusWindowCommand(id) {
        const w = windows.find(w => w.id === id)
        return w ? command("window", [w.address, w.pid, w.stableId || null]) : []
    }
    function actionCommand(kind, id, destination) {
        if (kind === "window") return focusWindowCommand(id)
        const ws = allWorkspaces.find(w => w.id === (kind === "move" ? destination : id))
        if (!ws) return []
        if (kind === "workspace") return command(kind, ws.ref)
        const win = windows.find(w => w.id === id)
        return kind === "move" && win && win.workspace_id !== ws.id ? command("move", [win.address, win.pid, ws.ref, win.stableId || null]) : []
    }
    function focusWorkspaceById(id) {
        if (!streamConnected || !allWorkspaces.some(w => w.id === id)) return
        focusJob.queued = focusJob.active === id ? null : id
        drain()
    }
    function drain() {
        if (focusJob.active !== null || focusJob.running || focusJob.queued === null) return
        const id = focusJob.queued, argv = actionCommand("workspace", id, null)
        focusJob.queued = null
        if (!argv.length) return
        focusJob.active = id
        focusJob.command = argv
        focusJob.running = true
    }
    Process {
        id: focusJob
        property var active: null
        property var queued: null
        onExited: { active = null; Qt.callLater(root.drain) }
    }
    function nextLayout() {
        const argv = command("layout", null)
        if (argv.length) Quickshell.execDetached(argv)
    }
}
