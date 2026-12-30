pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "MonitorProfiles.js" as Profiles

Scope {
    id: root
    property var profiles: ({})
    property string targetId: ""
    readonly property bool custom: Object.keys(profiles).length > 0
    readonly property var screens: Quickshell.screens
    readonly property var metadata: CompositorService.backend?.outputInfo ?? ({})
    readonly property var connected: Profiles.ids(screens, metadata, profiles)
    readonly property var primary: screens[0] ?? null
    readonly property var target: (targetId ? screens[connected.indexOf(targetId)] : null)
        ?? (screens.includes(CompositorService.focusedScreen) ? CompositorService.focusedScreen : primary)
    readonly property var modules: Object.keys(BarConfig.moduleMeta)
    readonly property string path: BarConfig.configDir + "/monitor-layouts.json"
    property bool validFile: false
    property bool loaded: false
    // A saved EDID owner can look disconnected until the first compositor
    // snapshot arrives. Avoid mapping the borrowed panel on the wrong screen.
    readonly property bool waitingForIds: loaded && !startupExpired && !!CompositorService.backend
        && !Object.keys(metadata).length && (targetId.startsWith("edid:")
            || Object.keys(profiles).some(id => id.startsWith("edid:")))
    readonly property bool writable: validFile && !waitingForIds
    property bool startupExpired: false
    Timer {
        interval: 500
        running: root.loaded && !root.startupExpired
        onTriggered: root.startupExpired = true
    }

    function idFor(screen) { return connected[screens.indexOf(screen)] ?? "" }
    // QScreen can round a fractional Wayland scale up to the next integer.
    // Prefer a mapped layer's actual DPR when the backend has no metadata.
    property var surfaceScales: ({})
    function scaleFor(screen) {
        return metadata[screen?.name]?.scale || surfaceScales[screen?.name] || screen?.devicePixelRatio || 1
    }
    function selectTarget(screen) {
        if (!writable || (screen && !idFor(screen))) return
        targetId = idFor(screen)
        save()
    }

    // Existing files remain the defaults. Only Studio or a physical gesture
    // creates a local override. Legacy outputProfiles still apply by connector.
    function defaults(screen, part) {
        const first = screen === primary
        if (part === "bar" || part === "dock") {
            const bar = part === "bar"
            const placement = bar ? BarConfig.placement : DockConfig.placement
            const profile = placement.outputProfiles[screen?.name]
            const common = {
                enabled: placement.onScreen(screen) && placement.shown,
                position: profile?.position ?? placement.defaultEdge
            }
            return Object.assign(common, bar ? {
                style: BarConfig.style, workspaceStyle: BarConfig.workspaceStyle,
                compact: BarConfig.compact, showSeconds: true, moduleOrder: BarConfig.moduleOrder,
                hiddenModules: BarConfig.hiddenModules
            } : {
                iconSize: profile?.iconSize ?? DockConfig.iconSize,
                pinnedApps: DockConfig.pinnedApps,
                magnification: DockConfig.magnification, zoomPercent: DockConfig.zoomPercent,
                zoomSpeed: DockConfig.zoomSpeed, zoomRadius: DockConfig.zoomRadius
            })
        }
        if (part === "clock") return {
            enabled: first && WidgetConfig.clocksEnabled, style: WidgetConfig.clockStyle,
            position: WidgetConfig.clockPosition, showSeconds: WidgetConfig.clockShowSeconds,
            x: WidgetConfig.clockX, y: WidgetConfig.clockY, scale: WidgetConfig.clockScale
        }
        if (part === "stats") return {
            enabled: first && WidgetConfig.statsEnabled, mode: WidgetConfig.statsMode,
            position: WidgetConfig.statsPosition, orientation: WidgetConfig.statsOrientation,
            x: WidgetConfig.statsX, y: WidgetConfig.statsY, scale: WidgetConfig.statsScale
        }
        if (part === "grid") return {
            visible: WidgetConfig.gridVisible, snap: WidgetConfig.gridSnap, size: WidgetConfig.gridSize
        }
        if (part === "extensions") return {enabled: first, position: "auto"}
        return {enabled: false, position: "top", compact: false}
    }
    function settings(screen, part) {
        const base = defaults(screen, part)
        if (!screen || !loaded || waitingForIds || !screens.includes(screen)) return Object.assign(base, {enabled: false})
        if (!custom) return base
        return Profiles.resolve(profiles, connected, idFor(primary), idFor(screen), part, base)
    }
    function barThickness(bar) {
        return bar.position === "left" || bar.position === "right" ? Math.max(64, Math.round(68 * FontConfig.scale))
            : bar.style === "full" ? 44 : 52
    }
    function islandThickness(screen) {
        const island = settings(screen, "island")
        return !island.enabled ? 0 : island.compact ? 44 : 56
    }
    function inset(screen) {
        const bar = settings(screen, "bar")
        return bar.enabled ? barThickness(bar) : 0
    }
    function edge(screen, part) {
        const value = settings(screen, part)
        return value.enabled && (part !== "dock" || !DockConfig.presentation.suppressed) ? value.position : ""
    }
    function assigned(part) {
        return Object.keys(profiles).some(key => profiles[key][part]?.enabled !== undefined)
    }

    function put(next, screen, part, value) {
        const key = idFor(screen)
        const clean = Profiles.cleanPart(part, value, modules)
        if (!key || !clean) return
        // Preserve the objects for other parts and other outputs so their
        // delegates keep pointer grabs. Use disk order for stable undo deltas.
        const local = {}
        for (const kind of Profiles.parts) {
            const item = kind === part ? clean : next[key]?.[kind]
            if (item) local[kind] = item
        }
        next[key] = local
    }
    // Snapshot ownership once, including "off". Enabling a second bar must
    // not evict the existing legacy bar or turn it into a focus follower.
    function seed(next, part) {
        if (part === "grid" || assigned(part)) return
        for (const screen of screens)
            put(next, screen, part, {enabled: settings(screen, part).enabled})
    }
    function commit(next, screen) {
        if (!writable || Object.keys(next).length > 64) {
            DesktopFeedback.report("error", I18n.t("Не удалось сохранить раскладку", "Could not save layout"), screen)
            return
        }
        profiles = next
        save()
    }
    function patch(screen, part, changes) {
        if (!idFor(screen) || !Profiles.parts.includes(part)) return
        const next = Object.assign({}, profiles)
        seed(next, part)
        put(next, screen, part, Object.assign({}, settings(screen, part), changes))
        commit(next, screen)
    }
    function move(part, source, destination, changes) {
        if (part === "grid" || !idFor(source) || !idFor(destination) || !Profiles.parts.includes(part)) return
        const next = Object.assign({}, profiles)
        seed(next, part)
        const src = settings(source, part)
        if (source !== destination) put(next, source, part, Object.assign({}, src, {enabled: false}))
        put(next, destination, part, Object.assign({}, src, changes, {enabled: true}))
        commit(next, destination)
    }
    function copy(source, destination) {
        if (!idFor(source) || !idFor(destination) || source === destination) return
        const next = Object.assign({}, profiles)
        for (const part of Profiles.parts) {
            seed(next, part)
            put(next, destination, part, settings(source, part))
        }
        commit(next, destination)
    }
    function reset(screen) {
        const next = Object.assign({}, profiles)
        delete next[idFor(screen)]
        commit(next, screen)
    }
    function save() {
        if (writable) file.setText(JSON.stringify({version: 1, profiles, targetId}, null, 2) + "\n")
    }

    FileView {
        id: file
        path: root.path
        atomicWrites: true
        watchChanges: true
        preload: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: error => {
            root.validFile = error === FileViewError.FileNotFound
            if (root.validFile) {
                root.profiles = {}
                root.targetId = ""
            }
            root.loaded = true
        }
        onLoaded: {
            try {
                const value = JSON.parse(text())
                if (value.version !== 1 || !value.profiles || typeof value.profiles !== "object"
                    || Array.isArray(value.profiles)) throw new Error("Unsupported monitor layout")
                const next = Profiles.sanitize(value.profiles, root.modules)
                if (JSON.stringify(root.profiles) !== JSON.stringify(next)) root.profiles = next
                root.targetId = Profiles.validId(value.targetId) ? value.targetId : ""
                root.validFile = true
            } catch (e) {
                root.validFile = false
                console.warn("Fenestra: keeping last valid monitor layout", e)
            }
            root.loaded = true
        }
        onSaveFailed: DesktopFeedback.report("error", I18n.t("Ошибка записи раскладки", "Layout write failed"))
    }
}
