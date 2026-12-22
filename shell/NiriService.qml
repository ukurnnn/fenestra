pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "WorkspaceOverviewModel.js" as OverviewModel

Item {
    id: root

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
    readonly property string layoutLabel: {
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
    readonly property string socketPath: Quickshell.env("NIRI_SOCKET") || ""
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
        root.windows = arr
        var f = root.focusedFrom(arr)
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
                var copy = Object.assign({}, w)
                copy.is_focused = (fid !== null && fid !== undefined && w.id === fid)
                return copy
            })
            root.setWindows(arr)
        }
        else if (event.WorkspacesChanged) {
            const list = event.WorkspacesChanged.workspaces
            if (!Array.isArray(list)) return
            root.allWorkspaces = list.slice().sort((a, b) => a.idx - b.idx)
            root.retryDelay = 1000
            root.streamConnected = true
        }
        else if (event.KeyboardLayoutsChanged) {
            root.applyLayouts(event.KeyboardLayoutsChanged.keyboard_layouts)
        }
        else if (event.KeyboardLayoutSwitched) {
            root.keyboardLayoutIdx = event.KeyboardLayoutSwitched.idx
        }
        else if (event.WorkspaceActivated) {
            const { id, focused } = event.WorkspaceActivated
            const target = OverviewModel.lookup(root.allWorkspaces, id)
            if (!target) return  // a monitor may just have disappeared
            root.allWorkspaces = root.allWorkspaces.map(w => {
                // Active is per output; focus is global, and changes only for focused events.
                const nextActive = w.output === target.output ? w.id === id : w.is_active
                const nextFocus = focused ? w.id === id : w.is_focused
                return nextActive === w.is_active && nextFocus === w.is_focused ? w
                    : Object.assign({}, w, { is_active: nextActive, is_focused: nextFocus })
            })
        }
        else if (event.WorkspaceUrgencyChanged) {
            const id = event.WorkspaceUrgencyChanged.id
            const urgent = event.WorkspaceUrgencyChanged.urgent
            root.allWorkspaces = root.allWorkspaces.map(w => {
                if (w.id === id) {
                    const copy = Object.assign({}, w)
                    copy.is_urgent = urgent
                    return copy
                }
                return w
            })
        }
    }

    // Indices repeat on different outputs. The JSON protocol supports a stable Id,
    // unlike `niri msg action focus-workspace <index>` on Niri 26.04.
    function focusWorkspaceById(id) {
        const request = OverviewModel.focusWorkspace(root.allWorkspaces, id)
        if (!request || !root.socketPath || workspaceAction.payload) return
        workspaceAction.payload = JSON.stringify(request) + "\n"
        actionTimeout.restart()
        workspaceAction.connected = true
    }

    function finishWorkspaceAction() {
        actionTimeout.stop()
        workspaceAction.payload = ""
        workspaceAction.connected = false
    }

    Socket {
        id: workspaceAction
        path: root.socketPath
        property string payload: ""
        onConnectedChanged: if (connected && payload) {
            write(payload)
            flush()
        }
        onError: _error => root.finishWorkspaceAction()
        parser: SplitParser { onRead: _reply => root.finishWorkspaceAction() }
    }
    Timer { id: actionTimeout; interval: 2000; onTriggered: root.finishWorkspaceAction() }

    function focusWorkspace(idx) {
        Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", String(idx)])
    }
}

