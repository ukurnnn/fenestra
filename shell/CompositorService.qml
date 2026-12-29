pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "CompositorEnvironment.js" as Env
import "WorkspaceOverviewModel.js" as Overview

Item {
    id: root
    readonly property string compositorId: Env.select(Quickshell.env("XDG_CURRENT_DESKTOP"), Quickshell.env("NIRI_SOCKET"),
                                                      Quickshell.env("XDG_RUNTIME_DIR"), Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE"))
    readonly property string compositorName: compositorId === "niri" ? "Niri" : compositorId === "hyprland" ? "Hyprland" : "Wayland"
    readonly property var backend: compositorId === "niri" ? NiriService : compositorId === "hyprland" ? HyprlandService : null
    readonly property var allWorkspaces: backend?.allWorkspaces ?? []
    readonly property var windows: backend?.windows ?? []
    readonly property var focusedWindow: backend?.focusedWindow ?? null
    readonly property var focusedScreen: backend?.focusedScreen ?? Quickshell.screens[0] ?? null
    readonly property string layoutLabel: backend?.layoutLabel ?? "—"
    readonly property bool streamConnected: backend?.streamConnected ?? false
    readonly property string socketPath: backend?.socketPath ?? ""
    // A shell environment flag is permission to probe, not proof that the
    // currently running compositor has the native v2 lens implementation.
    // Don't infer capability from the client binary (it may be newer than
    // the server), cached marker files or the presence of a blur region.
    readonly property bool nativeGlassOptIn: compositorId === "niri"
        && Quickshell.env("FENESTRA_NIRI_GLASS") === "1"
    readonly property bool nativeGlassAvailable: nativeGlassOptIn
        && streamConnected && _nativeGlassServer
    property bool _nativeGlassServer: false
    property bool _nativeGlassPending: false

    function finishNativeGlass(available) {
        if (!_nativeGlassPending) return
        _nativeGlassPending = false
        nativeGlassTimeout.stop()
        nativeGlassProbe.connected = false
        _nativeGlassServer = available === true && nativeGlassOptIn && streamConnected
    }
    function refreshNativeGlass() {
        finishNativeGlass(false)
        _nativeGlassServer = false
        if (!nativeGlassOptIn || !streamConnected || !socketPath) return
        _nativeGlassPending = true
        nativeGlassTimeout.restart()
        nativeGlassProbe.connected = true
    }
    Socket {
        id: nativeGlassProbe
        path: root.nativeGlassOptIn ? root.socketPath : ""
        onConnectedChanged: if (connected && root._nativeGlassPending) {
            write('"Version"\n')
            flush()
        }
        onError: _error => root.finishNativeGlass(false)
        parser: SplitParser { onRead: line => {
            try {
                const version = JSON.parse(line).Ok?.Version
                root.finishNativeGlass(typeof version === "string"
                    && version.endsWith(" [fenestra-liquid-glass-v2]"))
            } catch (_error) { root.finishNativeGlass(false) }
        } }
    }
    Timer { id: nativeGlassTimeout; interval: 2000; onTriggered: root.finishNativeGlass(false) }
    Component.onCompleted: refreshNativeGlass()
    readonly property var logoutCommand: compositorId === "niri" ? ["niri", "msg", "action", "quit", "-s"]
            : compositorId === "hyprland" ? HyprlandService.command("logout", null) : []
    signal layoutSwitched()
    // A keyboard-layout change is acknowledged by the compositor later.
    // Only the next acknowledgement can consume the initiating output.
    property var layoutOrigin: null
    Timer { id: layoutTimeout; interval: 1500; onTriggered: root.layoutOrigin = null }
    Connections {
        target: root.backend
        function onLayoutSwitched() {
            root.layoutSwitched()
            root.layoutOrigin = null
            layoutTimeout.stop()
        }
    }

    function workspaceOccupied(id) { return windows.some(w => w.workspace_id === id) }
    function nextLayout(output) {
        if (!backend) return
        layoutOrigin = output ?? null
        layoutTimeout.restart()
        backend.nextLayout()
    }
    function focusWorkspaceById(id) { if (backend) backend.focusWorkspaceById(id) }
    function focusWindowCommand(id) {
        if (!Overview.lookup(windows, id)) return []
        if (compositorId === "niri") return ["niri", "msg", "action", "focus-window", "--id", String(id)]
        if (compositorId === "hyprland") return HyprlandService.focusWindowCommand(id)
        return []
    }

    property var _reply: null
    function finish(ok) {
        const reply = _reply
        if (!reply) return
        _reply = null
        timeout.stop()
        niriAction.connected = false
        niriAction.payload = ""
        if (hyprAction.running) hyprAction.running = false
        reply(ok)
    }
    // WorkspaceOverviewModel already restricts dispatch to these three intents.
    // Revalidate live IDs, then privately choose a protocol and acknowledge it.
    function requestAction(payload, callback) {
        if (typeof callback !== "function") return false
        const reject = () => { Qt.callLater(() => callback(false)); return false }
        if (_reply || hyprAction.running || !streamConnected || !payload?.Action || !socketPath) return reject()
        const a = payload.Action
        let normalized = null, kind = "", id = null, dest = null
        if (a.FocusWindow) {
            kind = "window"; id = a.FocusWindow.id; normalized = Overview.focusWindow(windows, id)
        } else if (a.FocusWorkspace) {
            kind = "workspace"; id = a.FocusWorkspace.reference?.Id; normalized = Overview.focusWorkspace(allWorkspaces, id)
        } else if (a.MoveWindowToWorkspace) {
            kind = "move"; id = a.MoveWindowToWorkspace.window_id; dest = a.MoveWindowToWorkspace.reference?.Id
            normalized = Overview.moveWindow(windows, allWorkspaces, id, dest)
        }
        if (!normalized) return reject()
        if (compositorId === "niri") {
            _reply = callback
            niriAction.payload = JSON.stringify(normalized) + "\n"
            timeout.restart()
            niriAction.connected = true
        } else if (compositorId === "hyprland") {
            const cmd = HyprlandService.actionCommand(kind, id, dest)
            if (!cmd.length) return reject()
            _reply = callback
            hyprAction.command = cmd
            timeout.restart()
            hyprAction.running = true
        } else return reject()
        return true
    }
    onStreamConnectedChanged: {
        if (!streamConnected) finish(false)
        refreshNativeGlass()
    }
    Socket {
        id: niriAction
        path: root.compositorId === "niri" ? root.socketPath : ""
        property string payload: ""
        onConnectedChanged: if (connected && payload) { write(payload); flush() }
        onError: _error => root.finish(false)
        parser: SplitParser { onRead: line => {
            try { root.finish(JSON.parse(line).Ok === "Handled") } catch (_error) { root.finish(false) }
        } }
    }
    Process { id: hyprAction; onExited: (code, status) => root.finish(code === 0 && status === 0) }
    Timer { id: timeout; interval: root.compositorId === "niri" ? 2000 : 8000; onTriggered: root.finish(false) }
}
