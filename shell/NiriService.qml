pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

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

    // Начальное состояние
    Process {
        id: initialFetch
        command: ["niri", "msg", "--json", "-j", "workspaces"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(this.text)
                    list.sort((a, b) => a.idx - b.idx)
                    root.allWorkspaces = list
                } catch (e) {
                }
            }
        }
    }

    // Окна и активное окно: начальная выборка + события event-stream.
    Process {
        id: windowsFetch
        command: ["niri", "msg", "--json", "windows"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(this.text)
                    if (Array.isArray(list)) root.setWindows(list)
                } catch (e) {
                }
            }
        }
    }

    // Одна выборка списка раскладок (имена статичны, дальше только события)
    Process {
        id: layoutsFetch
        command: ["niri", "msg", "-j", "keyboard-layouts"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const layouts = JSON.parse(this.text)
                    root.applyLayouts(layouts)
                } catch (e) {
                    // ignore
                }
            }
        }
    }

    // Поток событий в JSON
    Process {
        id: eventStream
        command: ["niri", "msg", "--json", "event-stream"]
        running: true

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
            restartTimer.running = true
        }
    }

    Timer {
        id: restartTimer
        interval: 1000
        repeat: false
        onTriggered: eventStream.running = true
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
            list.sort((a, b) => a.idx - b.idx)
            root.allWorkspaces = list
        }
        else if (event.KeyboardLayoutsChanged) {
            root.applyLayouts(event.KeyboardLayoutsChanged.keyboard_layouts)
        }
        else if (event.KeyboardLayoutSwitched) {
            root.keyboardLayoutIdx = event.KeyboardLayoutSwitched.idx
        }
        else if (event.WorkspaceActivated) {
            const id = event.WorkspaceActivated.id
            const focused = event.WorkspaceActivated.focused
            const arr = root.allWorkspaces.map(w => {
                const copy = Object.assign({}, w)
                if (w.id === id) {
                    copy.is_active = true
                    if (focused) copy.is_focused = true
                } else if (w.output === root.getOutputOf(id)) {
                    copy.is_active = false
                    copy.is_focused = false
                }
                return copy
            })
            root.allWorkspaces = arr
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

    function getOutputOf(id) {
        const ws = root.allWorkspaces.find(w => w.id === id)
        return ws ? ws.output : ""
    }

    function focusWorkspace(idx) {
        Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", String(idx)])
    }
}

