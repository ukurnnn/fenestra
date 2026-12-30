//@ pragma UseQApplication

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Notifications
import "."

ShellRoot {
    id: rootShell
    readonly property var desktopOsd: osd

    Component.onCompleted: Dependencies.reportMissing()
    GreeterPaletteSync {}
    GreeterDisplaySync {}

    // Mouse-invoked overlays belong to their actual layer surface, not the
    // last keyboard-focused monitor. Keyboard-only opens keep following focus.
    function invocationScreen(name) {
        return (name ? Quickshell.screens.find(s => s.name === name) : null) ?? MonitorLayouts.target
    }

    readonly property string repoDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, ""))
    readonly property string lockScreenPath: (repoDir.charAt(repoDir.length - 1) === "/" ? repoDir : repoDir + "/") + "LockScreen.qml"

    Process {
        id: lockScreenProc
        command: ["qs", "-p", rootShell.lockScreenPath]
        running: false
        onExited: (code, status) => {
            // A valid PAM service is only a preflight: the actual lock child
            // can still fail. A normal successful authentication exits zero.
            if (code !== 0 || status !== 0) rootShell.lockUnavailable("process")
        }
    }

    function lockUnavailable(state) {
        const reason = state === "process" ? I18n.t("Процесс экрана блокировки завершился с ошибкой. Проверьте состояние сеанса.",
                                                    "The lock process exited with an error. Verify the session is locked.")
            : state === "missing" ? I18n.t("Файл PAM quickshell не найден.", "The quickshell PAM service is missing.")
            : state === "invalid" ? I18n.t("Некорректная конфигурация PAM quickshell.", "The quickshell PAM configuration is malformed.")
            : I18n.t("Не удалось прочитать конфигурацию PAM quickshell.", "Could not read the quickshell PAM configuration.")
        // Unlike a notification, the OSD is visible even in Do Not Disturb.
        // An errored child is not a secure-state oracle: the compositor may
        // remain locked after a crash. Never claim that it did or did not lock.
        const title = state === "process"
            ? I18n.t("Блокировка экрана не подтверждена", "Screen lock could not be confirmed")
            : I18n.t("Экран НЕ заблокирован", "Screen is NOT locked")
        osd.showOsd({kind: "lock-error", icon: "!", label: title, muted: true})
        NotificationService.addNotification({appName: "Fenestra", summary: title,
            body: reason + " " + I18n.t("См. Диагностика и docs/CONFIGURATION.md.", "See Diagnostics and docs/CONFIGURATION.md."), urgency: 2})
        console.warn(title + ": " + reason)
    }

    Process {
        id: lockPreflight
        command: ["/usr/bin/env", "python3", "-B", rootShell.repoDir + "/tools/lock_pam.py"]
        stdout: StdioCollector { id: lockPreflightOutput }
        onExited: (code, status) => {
            const state = lockPreflightOutput.text.trim()
            if (code === 0 && status === 0 && state === "plausible") lockScreenProc.running = true
            else rootShell.lockUnavailable(state)
        }
    }

    function lockNow() {
        if (lockScreenProc.running || lockPreflight.running) return
        lockPreflight.running = true
    }

    // Register the shortcuts on the persistent shell before any layer windows.
    IpcHandler {
        target: "launcher"
        function toggle(): void {
            if (!appLauncher.visible) appLauncher.invokedOutput = MonitorLayouts.target?.name ?? ""
            appLauncher.opened = !appLauncher.opened
        }
        function isOpen(): bool { return appLauncher.opened }
    }

    IpcHandler {
        target: "controlcenter"
        function toggle(): void { controlCenter.visible = !controlCenter.visible }
        function open(page: string): void { controlCenter.openFrom(null, page) }
        function search(query: string): void { controlCenter.openSearch(query) }
        function isOpen(): bool { return controlCenter.visible }
        function current(): string { return controlCenter.currentPage }
    }

    IpcHandler {
        target: "workspaceoverview"
        function toggle(): void { overviewLoader.toggle() }
        function isOpen(): bool { return overviewLoader.open }
    }

    IpcHandler {
        target: "wallpaper"
        function toggle(): void { wallpaperPicker.toggleOn(rootShell.invocationScreen("")) }
        function open(): void { wallpaperPicker.openOn(rootShell.invocationScreen("")) }
        function close(): void { wallpaperPicker.dismiss() }
        function isOpen(): bool { return wallpaperPicker.visible && !wallpaperPicker.closing }
    }

    IpcHandler {
        target: "lock"
        function lock(): void { rootShell.lockNow() }
    }

    IpcHandler {
        target: "style"
        function set(name: string): string {
            var v = String(name).toLowerCase()
            if (v === "glass" || v === "classic" || v === "material") Theme.setUiStyle(v)
            return Theme.uiStyle
        }
        function cycle(): string {
            var order = ["glass", "classic", "material"]
            var i = order.indexOf(Theme.uiStyle)
            Theme.setUiStyle(order[(i + 1) % order.length])
            return Theme.uiStyle
        }
        function current(): string { return Theme.uiStyle }
        function effective(): string { return Theme.renderStyle }
    }

    IpcHandler {
        target: "dnd"
        function toggle(): string {
            NotificationService.toggleDnd()
            return NotificationService.dnd ? "on" : "off"
        }
        function enable(): string {
            NotificationService.setManualDnd(true)
            return NotificationService.dnd ? "on" : "off"
        }
        function disable(): string {
            NotificationService.setManualDnd(false)
            return NotificationService.dnd ? "on" : "off"
        }
        function set(state: string): string {
            var v = String(state).toLowerCase()
            if (v === "on" || v === "true" || v === "1") NotificationService.setManualDnd(true)
            else if (v === "off" || v === "false" || v === "0") NotificationService.setManualDnd(false)
            else if (v === "toggle") NotificationService.toggleDnd()
            return NotificationService.dnd ? "on" : "off"
        }
        function status(): string { return NotificationService.dnd ? "on" : "off" }
    }

    IpcHandler {
        target: "notifications"
        function open(): void { controlCenter.openPage("notifications") }
        function clear(): void { NotificationService.dismissAll() }
        function count(): int { return NotificationService.history ? NotificationService.history.length : 0 }
    }

    IpcHandler {
        target: "screenshot"
        function captureArea(): void { ScreenshotService.captureArea() }
        function captureScreen(): void { ScreenshotService.captureScreen() }
        function captureWindow(): void { ScreenshotService.captureWindow() }
        function recordStart(): void { ScreenshotService.startRecording() }
        function recordStop(): void { ScreenshotService.stopRecording() }
        function recordToggle(): string {
            ScreenshotService.toggleRecording()
            return ScreenshotService.recording ? "on" : "off"
        }
        function status(): string {
            if (ScreenshotService.recording) return "recording"
            if (ScreenshotService.finalizing) return "finalizing"
            if (ScreenshotService.busy) return "busy"
            return "idle"
        }
        function setDirectory(path: string): bool { return ScreenshotService.setDirectory(path) }
        function setRecordingDirectory(path: string): bool { return ScreenshotService.setRecordingDirectory(path) }
    }

    NotificationServer {
        id: notifServer
        keepOnReload: true
        actionsSupported: true
        bodyMarkupSupported: false
        bodyHyperlinksSupported: false
        bodyImagesSupported: false

        onNotification: (notif) => {
            if (ScreenshotService.shouldSuppressNiriNotification(notif)) {
                notif.tracked = true
                return
            }
            NotificationService.addNotification(notif)
            notif.tracked = true
        }
    }

    property bool _brightnessOsdReady: false

    readonly property var barTime: DisplayClocks.seconds
    Variants {
        id: desktops
        model: Quickshell.screens
        Desktop {}
    }
    Binding {
        target: MonitorLayouts
        property: "surfaceScales"
        value: {
            const scales = {}
            for (const d of desktops.instances) {
                if (d.output) scales[d.output.name] = d.surfaceScale
            }
            return scales
        }
    }
    function desktopFor(output) {
        return output ? desktops.instances.find(view => view.output === output) ?? null : null
    }
    function trigger(output, part) {
        return desktopFor(output)?.trigger(part) ?? null
    }

    component Desktop: Scope {
        id: desktop
        required property var modelData
        readonly property var output: modelData
        readonly property real surfaceScale: [mainPanel, dock, islandPanel, clockPanel, statsPanel, extensionWidgetPanel]
            .find(window => window.visible && window.devicePixelRatio > 0)?.devicePixelRatio ?? 0
        readonly property alias panel: mainPanel
        readonly property alias launcherDock: dock
        readonly property alias clockWidget: clockPanel
        readonly property alias statsWidget: statsPanel

        // Qt 6.8/Quickshell 0.3.0 can temporarily move a mapped QWindow to
        // the primary screen when its output is reconfigured. The model's
        // identity has not changed, so the original QML screen binding is
        // not necessarily evaluated again. Reassert that identity after
        // the compositor's configure, rather than letting it route input
        // or calculate geometry from an unrelated monitor.
        readonly property var ownedSurfaces: [mainPanel, dock, islandPanel,
                                               clockPanel, statsPanel, extensionWidgetPanel]
        readonly property bool outputConnected: !!output && Quickshell.screens.includes(output)
        readonly property var misplacedSurfaces: !outputConnected ? [] : ownedSurfaces.filter(win =>
            win.visible && win.screen?.name !== output.name)
        property int affinityAttempts: 0
        onMisplacedSurfacesChanged: if (!misplacedSurfaces.length) affinityAttempts = 0
        onOutputChanged: affinityAttempts = 0
        Timer {
            interval: 50
            repeat: true
            running: desktop.misplacedSurfaces.length > 0 && desktop.affinityAttempts < 4
            onTriggered: {
                if (!desktop.outputConnected) return
                desktop.affinityAttempts++
                for (const win of desktop.misplacedSurfaces) {
                    if (win.visible && win.screen?.name !== desktop.output.name)
                        win.screen = Qt.binding(() => desktop.output)
                }
            }
        }
        function trigger(part) {
            if (!mainPanel.visible) return null
            if (mainPanel.vertical) return sideRailLoader.item?.itemFor(part === "weather" ? "clock" : part) ?? null
            if (part === "clock") return clockText
            if (part === "weather") return weatherModule
            if (part === "power") return powerButton
            if (part === "mpris") return mprisContent
            return mainPanel.moduleItems[part] ?? null
        }
        // Called only by mounted Studio markers. Use logical coordinates
        // within the owning output and exclude the dock's reveal strip.
        function panelBounds(part) {
            if (part === "clock") return clockPanel.widgetRect
            if (part === "stats") return statsPanel.widgetRect
            if (part === "extensions") return extensionWidgetPanel.widgetRect
            if (part === "extensionsRight") return extensionWidgetPanel.secondaryWidgetRect
            if (part === "island") return islandPanel.bounds
            if (part === "dock")
                return Qt.rect(dock.restingX, dock.restingY, dock.dockW, dock.dockH)
            const rail = sideRailLoader.item
            const item = mainPanel.bar.style === "islands" ? mainPanel.contentItem
                : mainPanel.vertical ? (mainPanel.bar.style === "dynamic" ? rail?.notchItem : rail?.backgroundItem)
                : mainPanel.bar.style === "dynamic" ? (mainPanel.horizontalOverflow ? overflowBackground : dynamicBar)
                : monoBarBg
            const shape = item?.width && item.height ? item : mainPanel.contentItem
            const dx = mainPanel.effectivePosition === "right" ? (desktop.output?.width ?? mainPanel.width) - mainPanel.width : 0
            const dy = mainPanel.effectivePosition === "bottom" ? (desktop.output?.height ?? mainPanel.height) - mainPanel.height : 0
            return Qt.rect(dx + shape.x, dy + shape.y, shape.width, shape.height)
        }
        function studioBar() {
            if (!mainPanel.visible) return null
            const rail = sideRailLoader.item
            if (mainPanel.vertical && !rail) return null
            const viewport = mainPanel.vertical ? rail.blurClipItem
                : mainPanel.horizontalOverflow ? overflowFlick : mainPanel.contentItem
            const items = mainPanel.vertical ? rail.studioItems()
                : Object.values(mainPanel.moduleItems).concat([dynamicActivities])
            return { viewport, panel: mainPanel.contentItem,
                items: items.filter(item => item.visible && item.width > 0 && item.height > 0) }
        }

        PanelWindow {
            id: mainPanel
            screen: desktop.output
            readonly property var bar: MonitorLayouts.settings(output, "bar")
            readonly property bool detachedIsland: MonitorLayouts.settings(output, "island").enabled
            readonly property string effectivePosition: bar.position
            readonly property bool vertical: effectivePosition === "left" || effectivePosition === "right"
            readonly property int panelThickness: MonitorLayouts.barThickness(bar)
            readonly property bool motion: visible && Theme.motionEnabled
            visible: !!output && bar.enabled && Quickshell.screens.includes(output)
            anchors {
                top: mainPanel.effectivePosition !== "bottom"
                bottom: mainPanel.effectivePosition !== "top"
                left: mainPanel.effectivePosition !== "right"
                right: mainPanel.effectivePosition !== "left"
            }
            implicitWidth: mainPanel.vertical ? mainPanel.panelThickness : 0
            implicitHeight: mainPanel.vertical ? 0 : mainPanel.panelThickness
            color: "transparent"
            exclusiveZone: mainPanel.vertical ? mainPanel.panelThickness : (mainPanel.bar.style === "full" ? 40 : 48)

            readonly property var paintedNotch: mainPanel.vertical ? (sideRailLoader.item?.notchItem?.visible ? sideRailLoader.item.notchItem : null)
                : overflowBackground.visible ? overflowBackground : dynamicBar.visible ? dynamicBar : null

            // Use the same clipped silhouette for input and compositor blur.
            // Transparent gaps between tiles must pass clicks through to the desktop.
            function islandTarget(module, horizontal) {
                if (mainPanel.bar.style !== "islands") return null
                const tile = mainPanel.vertical ? sideRailLoader.item?.itemFor(module) : horizontal
                return tile?.visible ? tile : null
            }
            BackgroundEffect.blurRegion: Theme.glassEnabled && Theme.glassBlur ? paintedRegion : null
            mask: Region {
                id: paintedRegion
                Region { item: mainPanel.paintedNotch?.blurBody ?? null; radius: mainPanel.paintedNotch?.radius ?? 0 }
                Region { item: mainPanel.paintedNotch?.blurBridge ?? null }
                Region {
                    item: mainPanel.vertical && sideRailLoader.item?.backgroundItem?.visible
                          ? sideRailLoader.item.backgroundItem : null
                    radius: item?.effectiveRadius ?? 0
                }
                Region { item: monoBarBg.visible ? monoBarBg : null; radius: monoBarBg.effectiveRadius }
                Region { item: mainPanel.horizontalOverflow ? scrollArrows.itemAt(0) : null; radius: 8 }
                Region { item: mainPanel.horizontalOverflow ? scrollArrows.itemAt(1) : null; radius: 8 }
                // The scroll views clip their painted islands. Clip the complete
                // union as well, so passing modules cannot blur an unpainted area
                // (including the horizontal scroll-arrow gutters).
                Region {
                    Region { item: mainPanel.islandTarget("workspaces", wsIsland); radius: item?.effectiveRadius ?? 0 }
                    Region { item: mainPanel.islandTarget("window", windowIsland); radius: item?.effectiveRadius ?? 0 }
                    Region { item: mainPanel.islandTarget("mpris", mprisIsland); radius: item?.effectiveRadius ?? 0 }
                    Region { item: mainPanel.islandTarget("clock", centerIsland); radius: item?.effectiveRadius ?? 0 }
                    Region { item: mainPanel.islandTarget("power", powerIsland); radius: item?.effectiveRadius ?? 0 }
                    Region { item: mainPanel.islandTarget("tray", trayIsland); radius: item?.effectiveRadius ?? 0 }
                    Region { item: mainPanel.islandTarget("network", netIsland); radius: item?.effectiveRadius ?? 0 }
                    Region { item: mainPanel.islandTarget("layout", layoutIsland); radius: item?.effectiveRadius ?? 0 }
                    Region { item: mainPanel.islandTarget("sysmon", sysIsland); radius: item?.effectiveRadius ?? 0 }
                    Region { item: mainPanel.islandTarget("updates", updIsland); radius: item?.effectiveRadius ?? 0 }
                    Region { item: mainPanel.islandTarget("volume", volIsland); radius: item?.effectiveRadius ?? 0 }
                    Region { item: mainPanel.islandTarget("recording", null); radius: item?.effectiveRadius ?? 0 }
                    Region {
                        item: mainPanel.vertical ? sideRailLoader.item?.blurClipItem ?? mainPanel.contentItem
                            : mainPanel.horizontalOverflow ? overflowFlick : mainPanel.contentItem
                        intersection: Intersection.Intersect
                    }
                }
            }

            property var moduleItems: ({
                workspaces: wsIsland,
                window: windowIsland,
                mpris: mprisIsland,
                clock: centerIsland,
                volume: volIsland,
                sysmon: sysIsland,
                updates: updIsland,
                layout: layoutIsland,
                network: netIsland,
                tray: trayIsland,
                power: powerIsland
            })

            readonly property bool trayAvailable: trayRow.implicitWidth > 0
            onTrayAvailableChanged: Qt.callLater(applyBarLayout)
            function visibleOrder(section) {
                return (bar.moduleOrder[section] ?? []).filter(id => !bar.hiddenModules.includes(id))
            }
            function availableOrder(section, visual) {
                const order = visibleOrder(section).filter(id => id !== "tray" || trayAvailable)
                return visual && section === "right" ? order.reverse() : order
            }
            function shows(id) {
                return visible && ["left", "center", "right"].some(section => visibleOrder(section).includes(id))
            }
            readonly property var workspaces: Quickshell.screens.length > 1
                ? CompositorService.allWorkspaces.filter(w => !w.output || w.output === output?.name)
                : CompositorService.allWorkspaces
            readonly property var outputWindow: {
                if (Quickshell.screens.length < 2 || CompositorService.focusedScreen === output)
                    return CompositorService.focusedWindow
                const ws = workspaces.find(w => w.is_active)
                if (!ws) return null
                const wins = CompositorService.windows.filter(w => w.workspace_id === ws.id)
                return wins.find(w => w.id === ws.active_window_id) ?? (wins.length === 1 ? wins[0] : null)
            }
            function sectionWidth(section, gap) {
                const ids = availableOrder(section, false)
                return ids.reduce((sum, id) => sum + (moduleItems[id]?.width || 0), 0)
                       + Math.max(0, ids.length - 1) * gap
            }
            readonly property real horizontalGap: mainPanel.bar.style === "islands" ? 6 : 0
            readonly property real sectionLeftWidth: sectionWidth("left", horizontalGap)
            readonly property real sectionCenterWidth: sectionWidth("center", horizontalGap)
            readonly property real sectionRightWidth: sectionWidth("right", horizontalGap)
            readonly property real totalModuleWidth: sectionLeftWidth + sectionCenterWidth + sectionRightWidth
            readonly property bool horizontalOverflow: !mainPanel.vertical && width > 0
                && (mainPanel.bar.style === "dynamic"
                    ? sectionCenterWidth + 2 * (16 + Math.max(sectionLeftWidth, sectionRightWidth + dynamicActivities.implicitWidth)) > width
                    : totalModuleWidth + 2 * (8 + horizontalGap) > width)

            function resetItemAnchors(item) {
                item.leftIsland = null
                item.rightIsland = null
                item.anchors.left = undefined
                item.anchors.right = undefined
                item.anchors.top = undefined
                item.anchors.bottom = undefined
                item.anchors.horizontalCenter = undefined
                item.anchors.verticalCenter = undefined
                // Снятые anchors не сбрасывают y: без этого модуль остаётся
                // смещённым вниз на прежний topMargin и обрезается в острове.
                item.x = 0
                item.y = 0
            }

            function applyBarLayout() {
                var style = mainPanel.bar.style
                var edgeMargin = (style === "full") ? 4 : 8
                var gap = (style === "islands") ? 6 : 0
                var topMargin = (style === "full") ? 4 : 6
                var itemIds = Object.keys(moduleItems)

                if (mainPanel.vertical) {
                    if (dynamicActivities.parent !== dynamicRightRow) dynamicActivities.parent = dynamicRightRow
                    for (const id of itemIds) {
                        const item = moduleItems[id]
                        if (!item) continue
                        resetItemAnchors(item)
                        item.parent = mainPanel.contentItem
                        item.visible = false
                    }
                    return
                }

                if (horizontalOverflow) {
                    // Compact fall-back for small displays / high DPI: retain every
                    // module in an ordered scroll row, rather than overlaying sections.
                    for (const id of itemIds) {
                        const item = moduleItems[id]
                        if (!item) continue
                        resetItemAnchors(item)
                        item.parent = mainPanel.contentItem
                        item.visible = false
                    }
                    for (const section of ["left", "center", "right"]) {
                        for (const id of availableOrder(section, true)) {
                            const item = moduleItems[id]
                            if (!item) continue
                            item.parent = overflowRow
                            item.visible = true
                        }
                    }
                    if (style === "dynamic") dynamicActivities.parent = overflowRow
                    else dynamicActivities.parent = dynamicRightRow
                    return
                }
                if (dynamicActivities.parent !== dynamicRightRow) dynamicActivities.parent = dynamicRightRow

                if (style === "dynamic") {
                    // Один центрированный остров. Секции раскладываются как в
                    // островках: left прижат к левому краю, center — по центру
                    // экрана, right — к правому; список right визуально зеркален
                    // (в островках он якорится справа налево). Ширина симметрична
                    // относительно центра, поэтому рост идёт в обе стороны.
                    for (let d = 0; d < itemIds.length; d++) {
                        let dit = moduleItems[itemIds[d]]
                        if (dit && dit.parent !== mainPanel.contentItem)
                            dit.parent = mainPanel.contentItem
                    }
                    let groups = { left: dynamicLeftRow, center: dynamicCenterRow, right: dynamicRightRow }
                    let sections = ["left", "center", "right"]
                    let visibleIds = []
                    for (let s = 0; s < sections.length; s++) {
                        let sec = sections[s]
                        const dorder = availableOrder(sec, true)
                        for (let k = 0; k < dorder.length; k++) {
                            let did = dorder[k]
                            let ditem = moduleItems[did]
                            if (!ditem) continue
                            visibleIds.push(did)
                            resetItemAnchors(ditem)
                            ditem.visible = true
                            ditem.parent = groups[sec]
                            ditem.y = 0
                        }
                    }
                    for (let u = 0; u < itemIds.length; u++) {
                        let uid = itemIds[u]
                        let uit = moduleItems[uid]
                        if (!uit) continue
                        if (visibleIds.indexOf(uid) === -1) {
                            resetItemAnchors(uit)
                            uit.visible = false
                        }
                    }
                    return
                }

                // Остальные стили: модули снова на панели, острова не в Row.
                for (let r = 0; r < itemIds.length; r++) {
                    let rit = moduleItems[itemIds[r]]
                    if (!rit) continue
                    resetItemAnchors(rit)
                    rit.parent = mainPanel.contentItem
                    rit.visible = false
                }

                function applySection(section, side) {
                    const order = availableOrder(section, false)
                    var prev = null
                    for (let i = 0; i < order.length; i++) {
                        let id = order[i]
                        let item = moduleItems[id]
                        if (!item) continue
                        item.visible = true
                        item.anchors.top = mainPanel.contentItem.top
                        item.anchors.topMargin = topMargin
                        if (side === "left") {
                            if (prev === null) {
                                item.anchors.left = mainPanel.contentItem.left
                                item.anchors.leftMargin = edgeMargin
                            } else {
                                item.anchors.left = prev.right
                                item.anchors.leftMargin = gap
                            }
                        } else if (side === "right") {
                            if (prev === null) {
                                item.anchors.right = mainPanel.contentItem.right
                                item.anchors.rightMargin = edgeMargin
                            } else {
                                item.anchors.right = prev.left
                                item.anchors.rightMargin = gap
                            }
                        } else if (side === "center") {
                            if (prev) {
                                item.anchors.left = prev.right
                                item.anchors.leftMargin = gap
                            } else {
                                item.x = Qt.binding(() => {
                                    const total = order.reduce((sum, key) => sum + moduleItems[key].width, 0)
                                    const own = total + gap * Math.max(0, order.length - 1)
                                    const desired = (mainPanel.width - own) / 2
                                    const minX = edgeMargin + mainPanel.sectionLeftWidth + gap
                                    const maxX = mainPanel.width - edgeMargin - mainPanel.sectionRightWidth - gap - own
                                    return Math.round(Math.max(minX, Math.min(maxX, desired)))
                                })
                            }
                        }
                        if (prev && style === "islands") {
                            const left = side === "right" ? item : prev
                            const right = side === "right" ? prev : item
                            left.rightIsland = right
                            right.leftIsland = left
                        }
                        prev = item
                    }
                }

                applySection("left", "left")
                applySection("right", "right")
                applySection("center", "center")
            }

            // A profile write on a different screen also invalidates bar. Only
            // reparent module items when this output actually changed layout.
            readonly property string layoutKey: JSON.stringify([bar.style, bar.moduleOrder, bar.hiddenModules, effectivePosition])
            property bool ready: false
            Component.onCompleted: { ready = true; Qt.callLater(applyBarLayout) }
            onHorizontalOverflowChanged: Qt.callLater(applyBarLayout)
            onLayoutKeyChanged: if (ready) Qt.callLater(applyBarLayout)
            onEffectivePositionChanged: {
                if (!ready) return
                for (const win of [audioPopup, networkPopup, playerPopup, sysPopup.item,
                                   calendarPopup, weatherPopup, powerMenu]) {
                    if (win?.visible && win.screen === output) win.visible = false
                }
            }

            Behavior on implicitHeight { enabled: !mainPanel.vertical && mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

            Loader {
                id: sideRailLoader
                anchors.fill: parent
                active: mainPanel.visible && mainPanel.vertical
                sourceComponent: BarSideRail {
                    panelWindow: mainPanel
                    mediaSource: mprisContent
                    audioSource: volRow
                    networkSource: netRow
                    weatherSource: weatherModule
                    clockSource: clock
                    activities: dynamicActivities
                    onActionRequested: (module, alternate) => {
                        switch (module) {
                        case "window": overviewLoader.toggle(mainPanel.screen); break
                        case "clock": if (alternate) weatherPopup.toggleFromBar(mainPanel.screen)
                                      else calendarPopup.toggleFromBar(mainPanel.screen); break
                        case "mpris": if (alternate && mprisContent.player?.canTogglePlaying) mprisContent.player.togglePlaying()
                                      else playerPopup.toggleFromBar(mainPanel.screen); break
                        case "volume": audioPopup.toggleFromBar(mainPanel.screen); break
                        case "sysmon": sysPopup.toggleFromBar(mainPanel.screen); break
                        case "updates": controlCenter.openFrom(mainPanel.screen, "updates"); break
                        case "layout": CompositorService.nextLayout(mainPanel.screen); break
                        case "network": if (alternate) controlCenter.openFrom(mainPanel.screen, "network")
                                        else networkPopup.toggleFromBar(mainPanel.screen); break
                        case "microphone": dynamicActivities.activate("microphone"); break
                        case "power": if (alternate) powerButton.cycleProfile()
                                      else powerMenu.toggleFromBar(mainPanel.screen); break
                        case "recording": ScreenshotService.stopRecording(); break
                        case "timer": dynamicActivities.activate("timer"); break
                        case "dnd": dynamicActivities.activate("dnd"); break
                        case "devices": dynamicActivities.activate("devices"); break
                        case "operation": dynamicActivities.activate("operation"); break
                        }
                    }
                }
            }

            EdgeNotchSurface {
                id: overflowBackground
                attachedEdge: mainPanel.effectivePosition
                anchors.left: parent.left
                anchors.right: parent.right
                y: attachedEdge === "bottom" ? parent.height - height : 0
                height: 40
                visible: mainPanel.horizontalOverflow && mainPanel.bar.style === "dynamic"
                z: -1
            }
            Flickable {
                id: overflowFlick
                visible: mainPanel.horizontalOverflow
                readonly property real shoulderInset: overflowBackground.visible ? overflowBackground.notchFlare : 0
                x: 18 + shoulderInset
                width: Math.max(0, parent.width - 2 * x)
                height: overflowBackground.visible ? overflowBackground.height : parent.height
                anchors.verticalCenter: overflowBackground.visible ? overflowBackground.verticalCenter : parent.verticalCenter
                contentHeight: height
                contentWidth: Math.max(width, overflowRow.implicitWidth)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Row {
                    id: overflowRow
                    x: Math.max(0, (overflowFlick.width - implicitWidth) / 2)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: mainPanel.horizontalGap
                }
            }
            Repeater {
                id: scrollArrows
                model: [-1, 1]
                delegate: Rectangle {
                    required property int modelData
                    visible: mainPanel.horizontalOverflow
                    x: modelData < 0 ? overflowFlick.shoulderInset : mainPanel.width - width - overflowFlick.shoulderInset
                    anchors.verticalCenter: overflowFlick.verticalCenter
                    width: 18
                    height: 32
                    radius: 8
                    color: arrowHover.containsMouse ? Theme.chipFillHover : Theme.chipFill
                    opacity: (modelData < 0 ? overflowFlick.contentX > 0
                        : overflowFlick.contentX < overflowFlick.contentWidth - overflowFlick.width) ? 1 : 0.3
                    Text {
                        anchors.centerIn: parent
                        text: parent.modelData < 0 ? "‹" : "›"
                        color: Theme.fg
                        font.pixelSize: 20
                    }
                    MouseArea {
                        id: arrowHover
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true
                        onClicked: overflowFlick.contentX = Math.max(0, Math.min(overflowFlick.contentWidth - overflowFlick.width, overflowFlick.contentX + parent.modelData * Math.max(80, overflowFlick.width / 2)))
                    }
                }
            }

            GlassSurface {
                id: monoBarBg
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: mainPanel.bar.style === "full" ? 0 : 8
                anchors.rightMargin: mainPanel.bar.style === "full" ? 0 : 8
                anchors.topMargin: mainPanel.bar.style === "full" ? 0 : 6
                height: mainPanel.bar.style === "full" ? mainPanel.implicitHeight : 40
                radius: mainPanel.bar.style === "full" ? 0 : 20
                materialKind: "chrome"
                base: Theme.barSurfaceTint(Theme.glassPanel)
                edge: Theme.glassBorder
                highlight: mainPanel.bar.style !== "full"
                borderWidth: mainPanel.bar.style === "full" ? 0 : 1
                opacity: !mainPanel.vertical && (mainPanel.bar.style === "monolithic" || mainPanel.bar.style === "full") ? 1 : 0
                visible: opacity > 0
                z: -1
                animateColor: false

                Behavior on x { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.leftMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on radius { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on opacity { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.InOutQuad } }
                // color/border animations removed to avoid glass-mode flicker
            }

            // A centered notch grows inward from the selected screen edge.
            EdgeNotchSurface {
                id: dynamicBar
                readonly property bool active: !mainPanel.vertical && !mainPanel.horizontalOverflow && mainPanel.bar.style === "dynamic"
                readonly property real contentWidth: dynamicLeftRow.implicitWidth
                                                      + dynamicCenterRow.implicitWidth
                                                      + dynamicRightRow.implicitWidth
                readonly property bool hasContent: contentWidth > 0
                // Бар строго по центру экрана и максимально сжат: ширина = центр +
                // по бокам ровно столько, сколько нужно самой широкой боковой секции.
                // Часы по центру, левая секция прижата влево, правая — вправо.
                readonly property real edgePad: notchFlare + 6
                property real dropShift: active ? 0 : -(height + 12)

                anchors.horizontalCenter: parent.horizontalCenter
                // Do not conditionally set opposing anchors: both may briefly
                // bind during a side switch and stretch the explicit 40px body.
                y: attachedEdge === "bottom" ? parent.height - height - dropShift : dropShift
                height: dynamicActivities.visible ? 46 : 40
                Behavior on height { enabled: dynamicBar.active && mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                width: hasContent ? dynamicCenterRow.implicitWidth
                                    + 2 * (edgePad + Math.max(dynamicLeftRow.implicitWidth,
                                                              dynamicRightRow.implicitWidth))
                                  : 0
                attachedEdge: mainPanel.effectivePosition
                // Keep the Row measurable even if every optional module is hidden.
                visible: !mainPanel.vertical && !mainPanel.horizontalOverflow && (active || (hasContent && dropShift > -(height + 11)))
                z: -1

                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on dropShift { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Theme.materialMotion ? Easing.OutQuint : Easing.OutCubic } }

                Row {
                    id: dynamicLeftRow
                    anchors.left: parent.left
                    anchors.leftMargin: dynamicBar.edgePad
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0
                }

                Row {
                    id: dynamicCenterRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0
                }

                Row {
                    id: dynamicRightRow
                    anchors.right: parent.right
                    anchors.rightMargin: dynamicBar.edgePad
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0

                    DynamicActivities {
                        id: dynamicActivities
                        anchors.verticalCenter: parent.verticalCenter
                        active: mainPanel.visible && mainPanel.bar.style === "dynamic" && !mainPanel.detachedIsland
                        verticalRail: mainPanel.vertical
                        updatesModuleShown: mainPanel.shows("updates")
                        onOpenPageRequested: page => controlCenter.openFrom(mainPanel.screen, page)
                        onStopRecordingRequested: ScreenshotService.stopRecording()
                    }
                }
            }

            GlassSurface {
                id: wsIsland
                property string moduleId: "workspaces"
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.leftMargin: mainPanel.bar.style === "full" ? 4 : 8
                anchors.topMargin: mainPanel.bar.style === "full" ? 4 : 6
                height: mainPanel.bar.style === "full" ? 36 : 40
                width: mainPanel.bar.style === "dynamic" ? wsRow.implicitWidth + 6
                       : wsRow.implicitWidth + (mainPanel.bar.style === "full" ? 32 : 20)
                radius: mainPanel.bar.style === "full" ? 14 : 20
                materialKind: mainPanel.bar.style === "islands" ? "chrome" : "nested"
                base: mainPanel.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
                edge: mainPanel.bar.style === "islands" ? Theme.glassEdge : "transparent"
                highlight: mainPanel.bar.style === "islands"
                borderWidth: mainPanel.bar.style === "islands" ? 1 : 0
                animateColor: false
                Behavior on anchors.leftMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                // color/border animations removed to avoid glass-mode flicker
                Behavior on radius { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

                WorkspaceFlow {
                    id: horizontalWorkspaceFlow
                    anchors.fill: wsRow
                    source: wsRepeater
                    positioner: wsRow
                    screenName: mainPanel.screen?.name ?? ""
                    edge: mainPanel.effectivePosition
                    variant: mainPanel.bar.workspaceStyle
                }
                Row {
                    id: wsRow
                    anchors.centerIn: parent
                    // Crowded strips retain the widest bold numeral metrics; tighten
                    // only the gaps so the scroll viewport can still expose all cells.
                    spacing: mainPanel.bar.style === "dynamic" || wsRepeater.count > 12 ? 4 : 6

                    Text {
                        visible: wsRepeater.count === 0
                        text: "—"
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(12 * FontConfig.scale)
                        Accessible.name: I18n.t("Нет данных о рабочих столах", "No workspace data")
                    }
                    Repeater {
                        id: wsRepeater
                        model: mainPanel.visible && !mainPanel.vertical ? mainPanel.workspaces : []

                        delegate: WorkspaceIndicator {
                            required property var modelData
                            workspaceIndex: modelData.idx
                            workspaceKey: String(modelData.id)
                            outputName: modelData.output || ""
                            flow: horizontalWorkspaceFlow
                            edge: horizontalWorkspaceFlow.edge
                            variant: horizontalWorkspaceFlow.variant
                            workspaceName: modelData.name || ""
                            current: modelData.is_active === true
                            occupied: CompositorService.workspaceOccupied(modelData.id)
                            urgent: modelData.is_urgent === true
                            onActivated: CompositorService.focusWorkspaceById(modelData.id)
                        }
                    }
                }
            }

            GlassSurface {
                id: windowIsland
                property string moduleId: "window"
                anchors.left: wsIsland.right
                anchors.top: parent.top
                anchors.leftMargin: mainPanel.bar.style === "islands" ? 6 : 0
                anchors.topMargin: mainPanel.bar.style === "full" ? 4 : 6
                height: mainPanel.bar.style === "full" ? 36 : 40
                width: mainPanel.bar.style === "dynamic" ? windowRow.implicitWidth + 4
                       : windowRow.implicitWidth + (mainPanel.bar.style === "full" ? 32 : 20)
                radius: mainPanel.bar.style === "full" ? 14 : 20
                materialKind: mainPanel.bar.style === "islands" ? "chrome" : "nested"
                base: mainPanel.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
                edge: mainPanel.bar.style === "islands" ? Theme.glassEdge : "transparent"
                highlight: mainPanel.bar.style === "islands"
                borderWidth: mainPanel.bar.style === "islands" ? 1 : 0
                animateColor: false
                Behavior on anchors.leftMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on radius { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

                FocusedWindowModule {
                    id: windowRow
                    win: mainPanel.visible && !mainPanel.vertical ? mainPanel.outputWindow : null
                    anchors.centerIn: parent
                }
            }

            GlassSurface {
                id: mprisIsland
                property string moduleId: "mpris"
                anchors.left: windowIsland.right
                anchors.top: parent.top
                anchors.leftMargin: mainPanel.bar.style === "islands" ? 6 : 0
                anchors.topMargin: mainPanel.bar.style === "full" ? 4 : 6
                height: mainPanel.bar.style === "full" ? 36 : 40
                width: mainPanel.bar.style === "dynamic"
                       ? mprisContent.implicitWidth + 8 + (cavaRow.active ? cavaRow.implicitWidth + 4 : 0)
                       : mprisContent.implicitWidth + 28 + (cavaRow.active ? cavaRow.implicitWidth + 10 : 0)
                radius: mainPanel.bar.style === "full" ? 14 : 20
                materialKind: mainPanel.bar.style === "islands" ? "chrome" : "nested"
                base: mainPanel.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
                edge: mainPanel.bar.style === "islands" ? Theme.glassEdge : "transparent"
                highlight: mainPanel.bar.style === "islands"
                borderWidth: mainPanel.bar.style === "islands" ? 1 : 0
                animateColor: false
                innerGlow: Theme.mediaAccentActive ? Qt.rgba(Theme.mediaAccent.r, Theme.mediaAccent.g, Theme.mediaAccent.b, Math.min(0.5, Theme.glassInnerGlow.a + 0.12)) : Theme.glassInnerGlow
                Behavior on anchors.leftMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                // color/border animations removed to avoid glass-mode flicker
                Behavior on radius { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

                Row {
                    anchors.centerIn: parent
                    spacing: mainPanel.bar.style === "dynamic" ? 4 : 10

                    MprisModule {
                        viewport: mainPanel.horizontalOverflow ? overflowFlick : null
                        id: mprisContent
                        monitoring: mainPanel.shows("mpris") && !mainPanel.vertical
                        anchors.verticalCenter: parent.verticalCenter
                        popup: playerPopup
                    }

                    CavaModule {
                        viewport: mainPanel.horizontalOverflow ? overflowFlick : null
                        id: cavaRow
                        anchors.verticalCenter: parent.verticalCenter
                        active: mainPanel.visible && mprisIsland.visible && mprisContent.player !== null && mprisContent.player.isPlaying === true && Dependencies.available("cava")
                    }
                }
            }

            // ===== ЦЕНТР: Один островок =====
            GlassSurface {
                id: centerIsland
                property string moduleId: "clock"
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: mainPanel.bar.style === "full" ? 4 : 6
                height: mainPanel.bar.style === "full" ? 36 : 40
                width: centerRow.implicitWidth + (mainPanel.bar.style === "dynamic" ? 10 : 24)
                radius: mainPanel.bar.style === "full" ? 14 : 20
                materialKind: mainPanel.bar.style === "islands" ? "chrome" : "nested"
                base: mainPanel.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
                edge: mainPanel.bar.style === "islands" ? Theme.glassEdge : "transparent"
                highlight: mainPanel.bar.style === "islands"
                borderWidth: mainPanel.bar.style === "islands" ? 1 : 0
                animateColor: false
                Behavior on anchors.leftMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                // color/border animations removed to avoid glass-mode flicker
                Behavior on radius { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

                Item {
                    id: centerRow
                    anchors.centerIn: parent
                    // The horizontal body stays the same size, including its
                    // compositor blur/clip geometry. At large font sizes a
                    // two-line clock can be taller than that body (fallback
                    // fonts make it worse). Preserve the requested font scale
                    // by flowing the date alongside the time/weather instead.
                    // Base this decision on the stable target height, not the
                    // animated height, to avoid oscillation during style changes.
                    readonly property real bodyHeight: mainPanel.bar.style === "full" ? 36 : 40
                    readonly property bool singleLine: Theme.glassEnabled
                        && timeRow.implicitHeight + dateText.implicitHeight > bodyHeight - 4
                    readonly property real inlineGap: Math.round(10 * FontConfig.scale)
                    implicitWidth: singleLine ? timeRow.implicitWidth + inlineGap + dateText.implicitWidth
                        : Math.max(timeRow.implicitWidth, dateText.implicitWidth)
                    implicitHeight: singleLine ? Math.max(timeRow.implicitHeight, dateText.implicitHeight)
                        : timeRow.implicitHeight + dateText.implicitHeight
                    width: implicitWidth
                    height: implicitHeight

                    Row {
                        id: timeRow
                        x: centerRow.singleLine ? 0 : Math.round((centerRow.width - width) / 2)
                        y: centerRow.singleLine ? Math.round((centerRow.height - height) / 2) : 0
                        spacing: mainPanel.bar.style === "dynamic" ? 4 : 8

                        QtObject {
                            id: clock
                            property int precision: mainPanel.bar.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
                            readonly property date date: mainPanel.shows("clock")
                                ? (mainPanel.vertical || precision === SystemClock.Minutes ? DisplayClocks.minutes : barTime).date : new Date(0)
                        }

                        Text {
                            id: clockText
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰥔 " + (clock.precision === SystemClock.Seconds
                                  ? Qt.formatDateTime(clock.date, "HH:mm:ss")
                                  : Qt.formatDateTime(clock.date, "HH:mm"))
                            color: clockMouse.containsMouse ? Theme.barStatusInk(Theme.yellow)
                                : Theme.glassEnabled ? Theme.barStatusInk(Theme.fg) : Theme.fg
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((15) * FontConfig.scale)
                            Behavior on color { enabled: mainPanel.motion; ColorAnimation { duration: Theme.motionFeedback } }

                            MouseArea {
                                id: clockMouse
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.LeftButton) {
                                        calendarPopup.toggleFromBar(mainPanel.screen)
                                    } else if (mouse.button === Qt.RightButton) {
                                        const seconds = clock.precision !== SystemClock.Seconds
                                        if (MonitorLayouts.custom || Quickshell.screens.length > 1)
                                            MonitorLayouts.patch(mainPanel.screen, "bar", {showSeconds:seconds})
                                        else clock.precision = seconds ? SystemClock.Seconds : SystemClock.Minutes
                                    }
                                }
                            }
                        }

                        WeatherModule {
                            id: weatherModule
                            monitoring: mainPanel.shows("clock") || weatherPopup.visible || calendarPopup.visible
                            anchors.verticalCenter: parent.verticalCenter
                            popup: weatherPopup
                        }
                    }

                    Text {
                        id: dateText
                        x: centerRow.singleLine ? timeRow.width + centerRow.inlineGap : Math.round((centerRow.width - width) / 2)
                        y: centerRow.singleLine ? Math.round((centerRow.height - height) / 2) : timeRow.height
                        // Русская локаль: «Вт, 8 дек».
                        // Привязка к clock.date — иначе new Date() не реактивен.
                        text: I18n.dateShort(clock.date)
                        color: Theme.glassEnabled ? Theme.barStatusInk(Theme.fgMuted) : Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((9) * FontConfig.scale)}
                }
            }

            // ===== ПРАВЫЕ ОСТРОВКИ =====

            GlassSurface {
                id: powerIsland
                property string moduleId: "power"
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: mainPanel.bar.style === "full" ? 4 : 8
                anchors.topMargin: mainPanel.bar.style === "full" ? 4 : 6
                height: mainPanel.bar.style === "full" ? 36 : 40
                width: mainPanel.bar.style === "dynamic" ? powerRow.implicitWidth + 8
                       : powerRow.implicitWidth + (mainPanel.bar.style === "full" ? 32 : 20)
                radius: mainPanel.bar.style === "full" ? 14 : 20
                materialKind: mainPanel.bar.style === "islands" ? "chrome" : "nested"
                base: mainPanel.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
                edge: mainPanel.bar.style === "islands" ? Theme.glassEdge : "transparent"
                highlight: mainPanel.bar.style === "islands"
                borderWidth: mainPanel.bar.style === "islands" ? 1 : 0
                animateColor: false
                Behavior on anchors.leftMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                // color/border animations removed to avoid glass-mode flicker
                Behavior on radius { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

                Row {
                    id: powerRow
                    anchors.centerIn: parent
                    spacing: mainPanel.bar.style === "dynamic" ? 4 : 10

                    RecordingIndicator {
                        id: recordingIndicator
                        visible: mainPanel.bar.style !== "dynamic" && !mainPanel.detachedIsland && ScreenshotService.recording
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    PowerButton {
                        id: powerButton
                        anchors.verticalCenter: parent.verticalCenter
                        target: powerMenu
                    }
                }
            }

            GlassSurface {
                id: trayIsland
                property string moduleId: "tray"
                anchors.right: powerIsland.left
                anchors.top: parent.top
                anchors.rightMargin: mainPanel.bar.style === "islands" ? 6 : 0
                anchors.topMargin: mainPanel.bar.style === "full" ? 4 : 6
                height: mainPanel.bar.style === "full" ? 36 : 40
                width: mainPanel.bar.style === "dynamic" ? trayRow.implicitWidth + 8
                       : trayRow.implicitWidth + 20
                radius: mainPanel.bar.style === "full" ? 14 : 20
                materialKind: mainPanel.bar.style === "islands" ? "chrome" : "nested"
                base: mainPanel.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
                edge: mainPanel.bar.style === "islands" ? Theme.glassEdge : "transparent"
                highlight: mainPanel.bar.style === "islands"
                borderWidth: mainPanel.bar.style === "islands" ? 1 : 0
                animateColor: false
                Behavior on anchors.leftMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                // color/border animations removed to avoid glass-mode flicker
                Behavior on radius { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

                TrayModule {
                    id: trayRow
                    anchors.centerIn: parent
                    panelWindow: mainPanel
                }
            }

            GlassSurface {
                id: netIsland
                property string moduleId: "network"
                anchors.right: trayIsland.left
                anchors.top: parent.top
                anchors.rightMargin: mainPanel.bar.style === "islands" ? 6 : 0
                anchors.topMargin: mainPanel.bar.style === "full" ? 4 : 6
                height: mainPanel.bar.style === "full" ? 36 : 40
                width: mainPanel.bar.compact ? (mainPanel.bar.style === "full" ? 36 : 40)
                       : mainPanel.bar.style === "dynamic" ? netRow.implicitWidth + 8
                       : netRow.implicitWidth + 20
                radius: mainPanel.bar.style === "full" ? 14 : 20
                materialKind: mainPanel.bar.style === "islands" ? "chrome" : "nested"
                base: mainPanel.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
                edge: mainPanel.bar.style === "islands" ? Theme.glassEdge : "transparent"
                highlight: mainPanel.bar.style === "islands"
                borderWidth: mainPanel.bar.style === "islands" ? 1 : 0
                animateColor: false
                Behavior on anchors.leftMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                // color/border animations removed to avoid glass-mode flicker
                Behavior on radius { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

                MiniRing {
                    anchors.centerIn: parent
                    size: 26
                    icon: netRow.icon
                    value: netRow.connType === "none" ? 0
                         : netRow.connType === "ethernet" ? 1
                         : Math.max(0, netRow.signal) / 100
                    color: netRow.stateColor
                    visible: mainPanel.bar.compact
                    onClicked: networkPopup.toggleFromBar(mainPanel.screen)
                }

                NetworkModule {
                    id: netRow
                    onSettingsRequested: controlCenter.openFrom(mainPanel.screen, "network")
                    monitoring: networkPopup.visible || mainPanel.shows("network")
                    visible: !mainPanel.bar.compact
                    anchors.centerIn: parent
                    popup: networkPopup
                }
            }

            GlassSurface {
                id: layoutIsland
                property string moduleId: "layout"
                anchors.right: netIsland.left
                anchors.top: parent.top
                anchors.rightMargin: mainPanel.bar.style === "islands" ? 6 : 0
                anchors.topMargin: mainPanel.bar.style === "full" ? 4 : 6
                height: mainPanel.bar.style === "full" ? 36 : 40
                width: mainPanel.bar.style === "dynamic" ? layoutRow.implicitWidth + 8
                       : layoutRow.implicitWidth + 20
                radius: mainPanel.bar.style === "full" ? 14 : 20
                materialKind: mainPanel.bar.style === "islands" ? "chrome" : "nested"
                base: mainPanel.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
                edge: mainPanel.bar.style === "islands" ? Theme.glassEdge : "transparent"
                highlight: mainPanel.bar.style === "islands"
                borderWidth: mainPanel.bar.style === "islands" ? 1 : 0
                animateColor: false
                Behavior on anchors.leftMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                // color/border animations removed to avoid glass-mode flicker
                Behavior on radius { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

                Accessible.role: Accessible.Button
                Accessible.name: I18n.t("Раскладка клавиатуры", "Keyboard layout")
                Accessible.description: CompositorService.layoutLabel
                Accessible.onPressAction: if (layoutMouse.enabled) CompositorService.nextLayout(mainPanel.screen)
                LayoutModule {
                    id: layoutRow
                    anchors.centerIn: parent
                    hovered: layoutMouse.containsMouse
                    pressed: layoutMouse.pressed
                }
                MouseArea {
                    id: layoutMouse
                    anchors.fill: parent
                    enabled: CompositorService.streamConnected
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: CompositorService.nextLayout(mainPanel.screen)
                }
            }

            GlassSurface {
                id: sysIsland
                property string moduleId: "sysmon"
                anchors.right: layoutIsland.left
                anchors.top: parent.top
                anchors.rightMargin: mainPanel.bar.style === "islands" ? 6 : 0
                anchors.topMargin: mainPanel.bar.style === "full" ? 4 : 6
                height: mainPanel.bar.style === "full" ? 36 : 40
                width: mainPanel.bar.compact ? (mainPanel.bar.style === "full" ? 36 : 40)
                       : mainPanel.bar.style === "dynamic" ? sysRow.implicitWidth + 8
                       : sysRow.implicitWidth + 20
                radius: mainPanel.bar.style === "full" ? 14 : 20
                materialKind: mainPanel.bar.style === "islands" ? "chrome" : "nested"
                base: mainPanel.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
                edge: mainPanel.bar.style === "islands" ? Theme.glassEdge : "transparent"
                highlight: mainPanel.bar.style === "islands"
                borderWidth: mainPanel.bar.style === "islands" ? 1 : 0
                animateColor: false
                Behavior on anchors.leftMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                // color/border animations removed to avoid glass-mode flicker
                Behavior on radius { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

                MiniRing {
                    anchors.centerIn: parent
                    size: 26
                    icon: BarConfig.moduleMeta.sysmon.icon
                    value: SystemStats.cpuUsage / 100
                    color: SystemStats.cpuUsage > 80 ? Theme.red
                         : SystemStats.cpuUsage > 50 ? Theme.yellow
                         : Theme.accent
                    value2: SystemStats.ramUsage / 100
                    color2: SystemStats.ramUsage > 80 ? Theme.red
                          : SystemStats.ramUsage > 50 ? Theme.yellow
                          : Theme.accent2
                    visible: mainPanel.bar.compact
                    onClicked: sysPopup.toggleFromBar(mainPanel.screen)
                }

                SystemMonitorModule {
                    id: sysRow
                    visible: !mainPanel.bar.compact
                    anchors.centerIn: parent
                    popup: sysPopup
                }
            }

            GlassSurface {
                id: updIsland
                property string moduleId: "updates"
                anchors.right: sysIsland.left
                anchors.top: parent.top
                anchors.rightMargin: mainPanel.bar.style === "islands" ? 6 : 0
                anchors.topMargin: mainPanel.bar.style === "full" ? 4 : 6
                height: mainPanel.bar.style === "full" ? 36 : 40
                width: updRow.implicitWidth + (mainPanel.bar.style === "dynamic" ? 8 : 20)
                radius: mainPanel.bar.style === "full" ? 14 : 20
                materialKind: mainPanel.bar.style === "islands" ? "chrome" : "nested"
                base: mainPanel.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
                edge: mainPanel.bar.style === "islands" ? Theme.glassEdge : "transparent"
                highlight: mainPanel.bar.style === "islands"
                borderWidth: mainPanel.bar.style === "islands" ? 1 : 0
                animateColor: false
                Behavior on anchors.leftMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on radius { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

                BarStatusChip {
                    id: updRow
                    anchors.centerIn: parent
                    icon: "󰚰"
                    text: UpdatesService.hasUpdates ? String(UpdatesService.count) : ""
                    tone: UpdatesService.hasUpdates ? Theme.accent : Theme.fgMuted
                    hovered: updatesMouse.containsMouse
                    pressed: updatesMouse.pressed
                }

                MouseArea {
                    id: updatesMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: controlCenter.openFrom(mainPanel.screen, "updates")
                }
            }

            GlassSurface {
                id: volIsland
                property string moduleId: "volume"
                anchors.right: sysIsland.left
                anchors.top: parent.top
                anchors.rightMargin: mainPanel.bar.style === "islands" ? 6 : 0
                anchors.topMargin: mainPanel.bar.style === "full" ? 4 : 6
                height: mainPanel.bar.style === "full" ? 36 : 40
                width: mainPanel.bar.compact ? (mainPanel.bar.style === "full" ? 36 : 40)
                       : mainPanel.bar.style === "dynamic" ? volRow.implicitWidth + 8
                       : volRow.implicitWidth + 20
                radius: mainPanel.bar.style === "full" ? 14 : 20
                materialKind: mainPanel.bar.style === "islands" ? "chrome" : "nested"
                base: mainPanel.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
                edge: mainPanel.bar.style === "islands" ? Theme.glassEdge : "transparent"
                highlight: mainPanel.bar.style === "islands"
                borderWidth: mainPanel.bar.style === "islands" ? 1 : 0
                animateColor: false
                Behavior on anchors.leftMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on anchors.topMargin { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                // color/border animations removed to avoid glass-mode flicker
                Behavior on radius { enabled: mainPanel.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

                MiniRing {
                    anchors.centerIn: parent
                    size: 26
                    icon: !volRow.sinkAudio ? "󰕾"
                        : volRow.sinkAudio.muted ? "󰝟"
                        : volRow.sinkAudio.volume < 0.3 ? "󰕿"
                        : volRow.sinkAudio.volume < 0.7 ? "󰖀" : "󰕾"
                    value: volRow.sinkAudio ? volRow.sinkAudio.volume : 0
                    color: (volRow.sinkAudio && volRow.sinkAudio.muted) ? Theme.red : Theme.accent
                    value2: volRow.sourceAudio ? volRow.sourceAudio.volume : -1
                    color2: (volRow.sourceAudio && volRow.sourceAudio.muted) ? Theme.red : Theme.green
                    visible: mainPanel.bar.compact
                    onClicked: audioPopup.toggleFromBar(mainPanel.screen)
                }

                VolumeModule {
                    id: volRow
                    visible: !mainPanel.bar.compact
                    anchors.centerIn: parent
                    popup: audioPopup
                    osd: rootShell.desktopOsd
                }
            }
        }

        IslandPanel {
            id: islandPanel
            output: desktop.output
            clockSource: DisplayClocks.minutes
            onOpenPageRequested: page => controlCenter.openFrom(islandPanel.screen, page)
        }

        Dock {
            id: dock
            output: desktop.output
            statusBarPanel: mainPanel
            onLauncherRequested: {
                if (appLauncher.opened && appLauncher.screen === desktop.output) appLauncher.opened = false
                else {
                    appLauncher.invokedOutput = desktop.output.name
                    appLauncher.opened = true
                }
            }
        }

        // Share one passive guide on an output, even when both plates are shown.
        ClockPanel {
            id: clockPanel
            output: desktop.output
            editorCovered: WidgetConfig.editOn(output) && rootShell.widgetEditorCovered(screen)
            peerManipulating: statsPanel.manipulating && screen === statsPanel.screen
            peerWidgetRect: statsPanel.shown
                            ? statsPanel.widgetRect : Qt.rect(0, 0, 0, 0)
        }
        StatsPanel {
            id: statsPanel
            output: desktop.output
            editorCovered: WidgetConfig.editOn(output) && rootShell.widgetEditorCovered(screen)
            peerManipulating: clockPanel.manipulating && screen === clockPanel.screen
            gridOwner: !clockPanel.shown
        }
        ExtensionWidgetPanel { id: extensionWidgetPanel; output: desktop.output }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            const gone = name => !!name && !Quickshell.screens.some(s => s.name === name)
            if (gone(appLauncher.invokedOutput)) appLauncher.opened = false
            if (gone(controlCenter.invokedOutput)) controlCenter.visible = false
            if (gone(overviewLoader.invokedOutput)) overviewLoader.close()
        }
    }

    // Centralize focus handoff for both IPC and bar entry points. Passive
    // notifications and the OSD never own the keyboard.
    readonly property var interactiveWindows: [appLauncher, controlCenter, overviewLoader.item, wallpaperPicker,
        calendarPopup, weatherPopup, powerMenu, clipboardMenu, themeMenu, audioPopup,
        networkPopup, playerPopup, sysPopup]
    function dismissOtherWindows(openedWindow) {
        for (const other of interactiveWindows) {
            if (!other || other === openedWindow) continue
            // The launcher retains its native surface while painting a passive
            // exit frame. Its logical state alone owns focus and mouse input.
            if (other === appLauncher) appLauncher.opened = false
            else if (other === sysPopup && other.item instanceof PopupPanel) other.item.dismiss()
            else if (other instanceof PopupPanel) other.dismiss()
            else if (other.visible) other.visible = false
        }
    }
    Instantiator {
        model: rootShell.interactiveWindows
        delegate: Connections {
            required property var modelData
            target: modelData
            ignoreUnknownSignals: true
            function onVisibleChanged() {
                if (target === appLauncher || !target?.visible) return
                rootShell.dismissOtherWindows(target)
            }
            // Reversing a close on an already mapped popup does not emit a
            // native visibility signal, but must still hand off focus.
            function onClosingChanged() {
                if (target instanceof PopupPanel && target.visible && !target.closing)
                    rootShell.dismissOtherWindows(target)
            }
        }
    }

    AppLauncher {
        id: appLauncher
        property string invokedOutput: ""
        screen: rootShell.invocationScreen(invokedOutput)
        extensionService: ExtensionService
        settingsPages: controlCenter.pages.filter(page => !page.legacyNavigation)
        settingsIndex: controlCenter.searchIndex
        onSettingsRequested: page => controlCenter.openFrom(appLauncher.screen, page)
        onWallpaperRequested: wallpaperPicker.openOn(appLauncher.screen ?? rootShell.invocationScreen(""))
        onOpenedChanged: if (opened) rootShell.dismissOtherWindows(appLauncher)
        // Pin the original output during the passive exit and reset only once
        // the surface is unmapped. A rapid reverse must not move to a new screen.
        onVisibleChanged: if (!visible && !opened) invokedOutput = ""
    }

    WallpaperPicker {
        id: wallpaperPicker
        paletteMode: controlCenter.wallpaperColorMode
    }

    Loader {
        id: overviewLoader
        active: false
        readonly property bool open: !!item && item.visible
        function close() {
            if (item) item.visible = false
        }
        property string invokedOutput: ""
        function toggle(output) {
            if (!open) invokedOutput = (output ?? MonitorLayouts.target)?.name ?? ""
            active = true
            if (item) item.visible = !item.visible
        }
        sourceComponent: WorkspaceOverview {
            screen: rootShell.invocationScreen(overviewLoader.invokedOutput)
            onVisibleChanged: if (visible) {
                appLauncher.opened = false
                controlCenter.visible = false
            }
        }
    }

    Timer {
        interval: 15000
        running: overviewLoader.active && !overviewLoader.open
        onTriggered: overviewLoader.active = false
    }

    // Only the actual widget hitboxes rise for desktop editing. If an overlay
    // opens on this same output, its controls must be reachable over the plate.
    function widgetEditorCovered(output) {
        return interactiveWindows.some(ref => {
            const win = ref === sysPopup ? sysPopup.item : ref
            return (win === appLauncher ? appLauncher.opened : win?.visible && !win?.closing) && win.screen === output
        })
    }

    PowerMenu {
        id: powerMenu
        triggerItem: rootShell.trigger(screen, "power")
    }

    CalendarPopup {
        id: calendarPopup
        triggerItem: rootShell.trigger(screen, "clock")
        weatherModule: WeatherService
    }

    WeatherPopup {
        id: weatherPopup
        triggerItem: rootShell.trigger(screen, "weather")
        weatherModule: WeatherService
    }

    NotificationPopup {
        id: notificationPopup
        screen: MonitorLayouts.target
    }

    ClipboardMenu {
        id: clipboardMenu
    }

    ThemeMenu {
        id: themeMenu
        paletteName: controlCenter.colorPresetById(controlCenter.activeColorPreset)?.name ?? ""
    }

    PlayerPopup {
        id: playerPopup
        triggerItem: rootShell.trigger(screen, "mpris")
    }

    // Three graphs subscribe to SystemStats every second. Keep the samples for bar
    // and widgets, but create the popup (and its Canvas connections) only when shown.
    LazyLoader {
        id: sysPopup
        property bool visible: false
        active: visible
        property var pendingOutput: null
        function toggleFromBar(output) {
            const source = output ?? BarConfig.placement.screen
            if (item?.visible) { item.toggleFromBar(source); return }
            if (visible && pendingOutput === source) { visible = false; return }
            pendingOutput = source
            visible = !!source
        }
        onVisibleChanged: if (!visible) pendingOutput = null
        SystemMonitorPopup {
            triggerItem: rootShell.trigger(screen, "sysmon")
            // The first entrance must run after PopupReveal has initialized.
            Component.onCompleted: Qt.callLater(() => {
                if (!sysPopup.visible) return
                const source = sysPopup.pendingOutput
                if (source && Quickshell.screens.includes(source)) openOn(source)
                else sysPopup.visible = false
            })
            // Changing screen remaps the native layer and briefly emits
            // visible=false. Keep the loader alive until the move completes.
            onVisibleChanged: if (!visible) Qt.callLater(() => {
                if (!visible) sysPopup.visible = false
            })
        }
    }

    AudioPopup {
        id: audioPopup
        triggerItem: rootShell.trigger(screen, "volume")
        osd: rootShell.desktopOsd
    }

    NetworkPopup {
        id: networkPopup
        triggerItem: rootShell.trigger(screen, "network")
    }

    ControlCenter {
        id: controlCenter
        readonly property var desktopView: rootShell.desktopFor(layoutScreen)
        readonly property var clockWidgetScreen: desktopView?.output ?? null
        readonly property var statsWidgetScreen: clockWidgetScreen
        readonly property var clockMapPlacement: placementOn(layoutScreen, "clock")
        readonly property var statsMapPlacement: placementOn(layoutScreen, "stats")
        readonly property rect clockWidgetRect: boundsOn(layoutScreen, "clock")
        readonly property rect statsWidgetRect: boundsOn(layoutScreen, "stats")
        function boundsOn(output, part) {
            return rootShell.desktopFor(output)?.panelBounds(part) ?? Qt.rect(0, 0, 0, 0)
        }
        function placementOn(output, part) {
            const view = rootShell.desktopFor(output)
            return (part === "clock" ? view?.clockWidget : view?.statsWidget)?.mapPlacement ?? null
        }
        function studioBarOn(output) { return rootShell.desktopFor(output)?.studioBar() ?? null }
        function studioBar() { return studioBarOn(layoutScreen) }
        function panelBounds(part) { return boundsOn(layoutScreen, part) }
        readonly property rect clockWidgetSafeRect: desktopView?.clockWidget.safeRect ?? Qt.rect(0, 0, 0, 0)
        readonly property rect statsWidgetSafeRect: desktopView?.statsWidget.safeRect ?? Qt.rect(0, 0, 0, 0)
        readonly property rect clockWidgetAnchorSafeRect: desktopView?.clockWidget.anchorSafeRect ?? Qt.rect(0, 0, 0, 0)
        readonly property rect statsWidgetAnchorSafeRect: desktopView?.statsWidget.anchorSafeRect ?? Qt.rect(0, 0, 0, 0)
        property string invokedOutput: ""
        property bool changingScreen: false
        function openFrom(output, page) {
            if (inlineDialogOpen || !pages.some(p => p.id === page)) return
            const source = output ?? MonitorLayouts.target
            if (!source || !Quickshell.screens.includes(source)) return
            changingScreen = true
            invokedOutput = source.name
            layoutOutputId = MonitorLayouts.idFor(source)
            changingScreen = false
            openPage(page)
        }
        screen: rootShell.invocationScreen(invokedOutput)
        onVisibleChanged: if (visible) {
            appLauncher.opened = false
            overviewLoader.close()
            if (!invokedOutput) invokedOutput = screen?.name ?? ""
        } else if (!changingScreen) {
            invokedOutput = ""
            layoutOutputId = ""
        }
        panelWindow: desktopView?.panel ?? null
        appLauncher: appLauncher
        clipboardMenu: clipboardMenu
        calendarPopup: calendarPopup
        weatherPopup: weatherPopup
        themeMenu: themeMenu
        powerMenu: powerMenu
        audioPopup: audioPopup
        networkPopup: networkPopup
        playerPopup: playerPopup
        networkModule: BarNetworkService
        weatherModule: WeatherService
        osd: rootShell.desktopOsd
    }

    Osd { id: osd }

    Connections {
        target: DesktopFeedback
        function onReported(state, message, output) {
            osd.showOsd({kind:state, icon:state === "error" ? "!" : state === "progress" ? "…" : "✓",
                         label:message, muted:state === "error"}, output ?? (controlCenter.visible ? controlCenter.screen : null))
        }
    }

    Connections {
        target: BrightnessService
        function onPercentChanged() {
            if (!BrightnessService.available) return
            if (!rootShell._brightnessOsdReady) {
                rootShell._brightnessOsdReady = true
                return
            }
            if (osd.showing && osd.kind === "brightness" && osd.value === BrightnessService.percent) return
            osd.showOsd({
                kind: "brightness",
                icon: BrightnessService.percent >= 67 ? "󰃠" : (BrightnessService.percent >= 34 ? "󰃟" : "󰃞"),
                label: I18n.t("Яркость: ", "Brightness: ") + BrightnessService.percent + "%",
                value: BrightnessService.percent
            }, controlCenter.visible && controlCenter.currentPage === "display" ? controlCenter.screen : null)
        }
    }

    Connections {
        target: CompositorService
        function onLayoutSwitched() {
            osd.showOsd({
                kind: "layout",
                icon: "󰌌",
                label: I18n.t("Раскладка: ", "Layout: ") + CompositorService.layoutLabel,
                value: -1
            }, CompositorService.layoutOrigin)
        }
    }
}
