pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "WorkspaceOverviewModel.js" as OverviewModel
import "CompositorEnvironment.js" as Env
import "CompositorSnapshot.js" as Snapshot

Item {
    id: root

    // wl_output may omit serials and round fractional scales. Ask for the
    // read-only snapshot on stream connection and topology changes only.
    property var outputInfo: ({})
    readonly property string topology: JSON.stringify(Quickshell.screens.map(s =>
        [s.name, s.x, s.y, s.width, s.height, s.orientation, s.devicePixelRatio]))
    onTopologyChanged: if (streamConnected) queryOutputs.restart()
    onStreamConnectedChanged: {
        if (streamConnected) queryOutputs.restart()
        else {
            queryOutputs.stop()
            outputsTimeout.stop()
            outputs.connected = false
            outputInfo = {}
        }
    }
    Timer {
        id: queryOutputs
        interval: 80
        onTriggered: {
            if (!root.socketPath || !root.streamConnected) return
            outputs.connected = false
            outputs.connected = true
            outputsTimeout.restart()
        }
    }
    Timer { id: outputsTimeout; interval: 1500; onTriggered: outputs.connected = false }
    Socket {
        id: outputs
        path: root.socketPath
        onConnectedChanged: if (connected) {
            write('"Outputs"\n')
            flush()
        }
        parser: SplitParser { onRead: line => {
            outputsTimeout.stop()
            outputs.connected = false
            try {
                const data = JSON.parse(line).Ok?.Outputs
                if (!data || !root.streamConnected) return
                const next = {}
                for (const [name, info] of Object.entries(data)) {
                    if (info?.logical) next[name] = {model:info.model, serial:info.serial, scale:info.logical.scale}
                }
                if (!Snapshot.same(root.outputInfo, next)) root.outputInfo = next
            } catch (_) {} // Quickshell's output information remains usable.
        } }
    }

    property var allWorkspaces: []
    readonly property var focusedScreen: {
        const screens = Quickshell.screens
        if (screens.length <= 1) return screens[0] ?? null
        const current = allWorkspaces.find(workspace => workspace.is_focused)
        return screens.find(screen => screen.name === current?.output) ?? screens[0]
    }

    property var windows: []
    property var focusedWindow: null

    // Индекс текущей раскладки (приходит из event-stream, без поллинга)
    property int keyboardLayoutIdx: 0
    property var layoutNames: []
    signal layoutSwitched()
    readonly property string layoutLabel: {
        if (!streamConnected && !layoutNames.length) return "—"
        const name = String(layoutNames[keyboardLayoutIdx] || "").trim()
        if (!name) return keyboardLayoutIdx === 0 ? "EN" : keyboardLayoutIdx === 1 ? "RU" : String(keyboardLayoutIdx + 1)
        if (/^English/i.test(name)) return "EN"
        if (/^Russian/i.test(name)) return "RU"
        return name.slice(0, 3).toUpperCase()
    }

    function applyLayouts(layouts) {
        if (!layouts || !Number.isInteger(layouts.current_idx)) return
        if (Array.isArray(layouts.names)) root.layoutNames = layouts.names
        root.keyboardLayoutIdx = layouts.current_idx
    }

    function nextLayout() {
        Quickshell.execDetached(["niri", "msg", "action", "switch-layout", "next"])
    }

    // Niri sends the complete workspace/window/layout snapshots on every connection.
    // Separate CLI queries can finish later and overwrite newer stream deltas.
    readonly property string socketPath: Env.select(Quickshell.env("XDG_CURRENT_DESKTOP"), Quickshell.env("NIRI_SOCKET"),
                                                     Quickshell.env("XDG_RUNTIME_DIR"), Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")) === "niri"
            ? Quickshell.env("NIRI_SOCKET") : ""
    property bool streamConnected: false
    property int retryDelay: 1000

    Process {
        id: eventStream
        command: ["niri", "msg", "--json", "event-stream"]
        running: root.socketPath !== ""

        stdout: SplitParser {
            onRead: line => {
                try {
                    const event = JSON.parse(line)
                    root.handleNiriEvent(event)
                } catch (e) {
                    // игнорируем не-JSON строки (например, "Started reading events.")
                }
            }
        }

        onExited: (code, status) => {
            root.streamConnected = false
            root.allWorkspaces = []
            root.setWindows([])
            root.layoutNames = []
            root.keyboardLayoutIdx = 0
            // IDs belong to this compositor session. Never replay a click across reconnect.
            workspaceAction.queuedId = null
            root.finishWorkspaceAction()
            if (root.socketPath) restartTimer.restart()
        }
    }

    Timer {
        id: restartTimer
        interval: root.retryDelay
        repeat: false
        onTriggered: {
            root.retryDelay = Math.min(30000, root.retryDelay * 2)
            eventStream.running = true
        }
    }

    function focusedFrom(list) {
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].is_focused === true) return list[i]
        }
        return null
    }

    function setWindows(list) {
        var arr = []
        var src = list || []
        for (let i = 0; i < src.length; i++) {
            if (src[i] && typeof src[i] === "object") arr.push(src[i])
        }
        if (!Snapshot.same(root.windows, arr)) root.windows = arr
        var f = root.focusedFrom(arr)
        if (!Snapshot.same(root.focusedWindow, f))
            root.focusedWindow = f ? Object.assign({}, f) : null
    }

    function workspaceOccupied(wsId) {
        var list = root.windows || []
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].workspace_id === wsId) return true
        }
        return false
    }

    function handleNiriEvent(event) {
        if (event.WindowsChanged) {
            root.setWindows(event.WindowsChanged.windows || [])
        }
        else if (event.WindowOpenedOrChanged) {
            const win = event.WindowOpenedOrChanged.window
            if (win) {
                let arr = (root.windows || []).slice()
                let found = -1
                for (let wi = 0; wi < arr.length; wi++) {
                    if (arr[wi] && arr[wi].id === win.id) { found = wi; break }
                }
                if (win.is_focused) {
                    arr = arr.map(w => w.id !== win.id && w.is_focused
                        ? Object.assign({}, w, { is_focused: false }) : w)
                }
                if (found >= 0) arr[found] = win
                else arr.push(win)
                root.setWindows(arr)
            }
        }
        else if (event.WindowClosed) {
            const closedId = event.WindowClosed.id
            root.setWindows((root.windows || []).filter(w => w && w.id !== closedId))
        }
        else if (event.WindowFocusChanged) {
            const fid = event.WindowFocusChanged.id
            const arr = (root.windows || []).map(w => {
                const focused = fid !== null && fid !== undefined && w.id === fid
                return focused === w.is_focused ? w : Object.assign({}, w, {is_focused: focused})
            })
            root.setWindows(arr)
        }
        else if (event.WorkspacesChanged) {
            const list = event.WorkspacesChanged.workspaces
            if (!Array.isArray(list)) return
            root.setWorkspaces(list.slice().sort((a, b) => a.idx - b.idx))
            root.retryDelay = 1000
            root.streamConnected = true
        }
        else if (event.KeyboardLayoutsChanged) {
            root.applyLayouts(event.KeyboardLayoutsChanged.keyboard_layouts)
        }
        else if (event.KeyboardLayoutSwitched) {
            const idx = event.KeyboardLayoutSwitched.idx
            if (Number.isInteger(idx) && idx >= 0 && idx !== root.keyboardLayoutIdx) {
                root.keyboardLayoutIdx = idx
                if (root.streamConnected) root.layoutSwitched()
            }
        }
        else if (event.WorkspaceActivated) {
            const { id, focused } = event.WorkspaceActivated
            const target = OverviewModel.lookup(root.allWorkspaces, id)
            if (!target) return  // a monitor may just have disappeared
            root.setWorkspaces(root.allWorkspaces.map(w => {
                // Active is per output; focus is global, and changes only for focused events.
                const nextActive = w.output === target.output ? w.id === id : w.is_active
                const nextFocus = focused ? w.id === id : w.is_focused
                return nextActive === w.is_active && nextFocus === w.is_focused ? w
                    : Object.assign({}, w, { is_active: nextActive, is_focused: nextFocus })
            }))
        }
        else if (event.WorkspaceUrgencyChanged) {
            const id = event.WorkspaceUrgencyChanged.id
            const urgent = event.WorkspaceUrgencyChanged.urgent
            root.setWorkspaces(root.allWorkspaces.map(w => {
                if (w.id === id && w.is_urgent !== urgent) {
                    const copy = Object.assign({}, w)
                    copy.is_urgent = urgent
                    return copy
                }
                return w
            }))
        }
    }

    // Publish only real changes. Duplicate focus/activation messages should
    // not refresh every workspace delegate, dock group or launcher model.
    function setWorkspaces(list) {
        if (!Snapshot.same(root.allWorkspaces, list)) root.allWorkspaces = list
    }

    // Indices repeat on different outputs. The JSON protocol supports a stable Id,
    // unlike `niri msg action focus-workspace <index>` on Niri 26.04.
    function focusWorkspaceById(id) {
        if (!root.socketPath || !OverviewModel.lookup(root.allWorkspaces, id)) return
        // At most one action on the wire and the newest intent waiting behind it.
        // Clicking back to the in-flight destination cancels any queued detour.
        workspaceAction.queuedId = id === workspaceAction.activeId ? null : id
        root.drainWorkspaceAction()
    }

    function drainWorkspaceAction() {
        if (workspaceAction.activeId !== null || workspaceAction.queuedId === null) return
        const id = workspaceAction.queuedId
        workspaceAction.queuedId = null
        // Hotplug or a workspace deletion may invalidate a target while we wait.
        const request = OverviewModel.focusWorkspace(root.allWorkspaces, id)
        if (!request) return
        workspaceAction.activeId = id
        workspaceAction.payload = JSON.stringify(request) + "\n"
        actionTimeout.restart()
        workspaceAction.connected = true
    }

    function finishWorkspaceAction() {
        if (workspaceAction.activeId === null) return
        actionTimeout.stop()
        workspaceAction.activeId = null
        workspaceAction.payload = ""
        workspaceAction.connected = false
        // Leave the previous socket's notification stack before opening the next one.
        if (workspaceAction.queuedId !== null) Qt.callLater(root.drainWorkspaceAction)
    }

    Socket {
        id: workspaceAction
        path: root.socketPath
        property var activeId: null
        property var queuedId: null
        property string payload: ""
        onConnectedChanged: {
            if (connected && payload) {
                write(payload)
                flush()
            } else if (!connected) {
                root.finishWorkspaceAction()
            }
        }
        onError: _error => root.finishWorkspaceAction()
        parser: SplitParser { onRead: _reply => root.finishWorkspaceAction() }
    }
    Timer { id: actionTimeout; interval: 2000; onTriggered: root.finishWorkspaceAction() }

    function focusWorkspace(idx) {
        Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", String(idx)])
    }
}

