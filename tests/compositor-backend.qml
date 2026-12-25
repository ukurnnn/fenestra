import QtQuick
import Quickshell
import Quickshell.Io
import "../shell"

ShellRoot {
    id: root
    property int edits: 0
    property int ack: -1
    property int workspaceChanges: 0
    property int windowChanges: 0
    property int focusChanges: 0
    property int niriWindows: 0
    property int niriWorkspaces: 0
    property int niriFocus: 0
    Connections {
        target: NiriService
        function onAllWorkspacesChanged() { root.niriWorkspaces++ }
        function onWindowsChanged() { root.niriWindows++ }
        function onFocusedWindowChanged() { root.niriFocus++ }
    }
    Connections {
        target: CompositorService
        function onLayoutSwitched() { root.edits++ }
        function onAllWorkspacesChanged() { root.workspaceChanges++ }
        function onWindowsChanged() { root.windowChanges++ }
        function onFocusedWindowChanged() { root.focusChanges++ }
    }
    IpcHandler {
        target: "backendqa"
        function state(): string {
            const s = CompositorService
            return JSON.stringify({backend:s.compositorId, up:s.streamConnected, ws:s.allWorkspaces,
                windows:s.windows, focus:s.focusedWindow?.id, screen:s.focusedScreen?.name,
                layout:s.layoutLabel, changes:root.edits, ack:root.ack, logout:s.logoutCommand.length,
                workspaceChanges:root.workspaceChanges, windowChanges:root.windowChanges, focusChanges:root.focusChanges})
        }
        // No real Niri process: inject the same parsed JSON that its reader
        // would receive, and observe actual QML change signals.
        function niriEvent(payload: string): string {
            NiriService.handleNiriEvent(JSON.parse(payload))
            return JSON.stringify({windowChanges:root.niriWindows, workspaceChanges:root.niriWorkspaces,
                focusChanges:root.niriFocus, windows:NiriService.windows, ws:NiriService.allWorkspaces,
                focus:NiriService.focusedWindow?.id})
        }
        function focus(id: int): bool {
            root.ack = -1
            return CompositorService.requestAction({Action:{FocusWindow:{id:id}}},
                                                   ok => { root.ack = ok ? 1 : 0 })
        }
        function move(id: int, dest: int): bool {
            root.ack = -1
            return CompositorService.requestAction({Action:{MoveWindowToWorkspace:{window_id:id, reference:{Id:dest}}}},
                                                   ok => { root.ack = ok ? 1 : 0 })
        }
    }
}
