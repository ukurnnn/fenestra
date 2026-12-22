    // No production changes: arm a page-specific first-ready-frame timestamp.
    property string probeArmed: ""
    property double probeFrame: 0
    function probeReady(kind: string): void {
        if (probeArmed !== kind || probeFrame !== 0) return
        if (kind === "controlcenter") {
            const item = controlCenter.activePage
            if (!controlCenter.visible || !item || !item.visible || item.width <= 0 || item.height <= 0
                || controlCenter.activePageContentHeight <= 0 || controlCenter.currentPage !== "colors") return
        } else if (kind === "launcher") {
            if (!appLauncher.visible || appLauncher.contentItem.width <= 0 || appLauncher.contentItem.height <= 0) return
        } else {
            if (!overviewLoader.open || !overviewLoader.item || overviewLoader.item.contentItem.width <= 0
                || overviewLoader.item.contentItem.height <= 0) return
        }
        probeFrame = Date.now()
    }
    Connections {
        target: controlCenter.contentItem.Window.window
        function onFrameSwapped() { rootShell.probeReady("controlcenter") }
    }
    Connections {
        target: appLauncher.contentItem.Window.window
        function onFrameSwapped() { rootShell.probeReady("launcher") }
    }
    Connections {
        target: overviewLoader.item ? overviewLoader.item.contentItem.Window.window : null
        function onFrameSwapped() { rootShell.probeReady("workspaceoverview") }
    }
    IpcHandler {
        target: "hwbench"
        function arm(kind: string): bool {
            if (controlCenter.visible || appLauncher.visible || overviewLoader.open) return false
            rootShell.probeArmed = kind; rootShell.probeFrame = 0; return true
        }
        function frame(): string { return String(rootShell.probeFrame) }
    }
