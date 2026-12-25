import QtQuick
import Quickshell
import Quickshell.Io
import "../shell"

ShellRoot {
    IpcHandler {
        target: "glassprobeqa"
        function state(): string {
            return JSON.stringify({backend: CompositorService.compositorId,
                connected: CompositorService.streamConnected,
                pending: CompositorService._nativeGlassPending,
                available: CompositorService.nativeGlassAvailable})
        }
    }
}
