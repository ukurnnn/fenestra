import QtQuick
import Quickshell
import Quickshell.Io
import "../shell"

ShellRoot {
    id: root
    property int edits: 0
    property int ack: -1
    Connections {
        target: CompositorService
        function onLayoutSwitched() { root.edits++ }
    }
    IpcHandler {
        target: "backendqa"
        function state(): string {
            const s = CompositorService
            return JSON.stringify({backend:s.compositorId, up:s.streamConnected, ws:s.allWorkspaces,
                windows:s.windows, focus:s.focusedWindow?.id, screen:s.focusedScreen?.name,
                layout:s.layoutLabel, changes:root.edits, ack:root.ack, logout:s.logoutCommand.length})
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
