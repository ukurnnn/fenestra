pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// A transient presentation rule. Never change DockConfig.enabled or launch a process.
QtObject {
    id: rules
    property var appIds: []
    readonly property string filePath: (Quickshell.env("XDG_CONFIG_HOME") ||
        (Quickshell.env("HOME") + "/.config")) + "/quickshell/profile-rules.json"
    readonly property bool suppressed: appIds.length > 0
        && appIds.includes(CompositorService.focusedWindow?.app_id ?? "")
    function load(raw) {
        try {
            const data = JSON.parse(raw)
            const values = data.hiddenDockApps
            if (data.version === 1 && Array.isArray(values) && values.length <= 32
                    && values.every(value => typeof value === "string" && value.length > 0 &&
                        value.length <= 200 && value === value.trim() && !/[\x00-\x1f\x7f]/.test(value))) {
                appIds = values
                return
            }
        } catch (_) {}
        appIds = []
    }
    readonly property FileView config: FileView {
        path: rules.filePath
        watchChanges: true
        preload: true
        printErrors: false
        onLoaded: rules.load(text())
        onLoadFailed: rules.appIds = []
        onFileChanged: reload()
    }
}
