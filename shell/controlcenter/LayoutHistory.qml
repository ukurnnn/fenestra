import QtQuick
import ".."

QtObject {
    id: history
    // Keep deltas only. A change to another preference between two gestures
    // must not be reverted by undoing a drag.
    property var past: []
    property var future: []
    property var baseline: null
    readonly property var sources: [
        [WidgetConfig, ["clockPosition", "clockX", "clockY", "clockScale", "clocksEnabled",
                        "statsPosition", "statsX", "statsY", "statsScale", "statsEnabled",
                        "gridVisible", "gridSnap", "gridSize"]],
        [BarConfig, ["position", "globallyEnabled", "moduleOrder", "hiddenModules"]],
        [DockConfig, ["position", "enabled"]],
        [BarConfig.placement, ["outputProfiles"]],
        [DockConfig.placement, ["outputProfiles"]],
        [MonitorLayouts, ["profiles", "targetId"]]
    ]
    function begin() {
        baseline = sources.map(([owner, keys]) => keys.map(k => JSON.stringify(owner[k])))
    }
    function finish() {
        if (!baseline) return
        const changes = []
        sources.forEach(([owner, keys], i) => keys.forEach((key, j) => {
            const after = JSON.stringify(owner[key])
            if (baseline[i][j] !== after)
                changes.push({i, key, before:baseline[i][j], after})
        }))
        baseline = null
        if (!changes.length) return
        past = past.slice(-49).concat([changes])
        future = []
    }
    function replay(redo) {
        const stack = redo ? future : past
        if (baseline || !stack.length) return
        const delta = stack[stack.length - 1]
        if (!MonitorLayouts.writable && delta.some(d => sources[d.i][0] === MonitorLayouts)) return
        if (delta.some(d => JSON.stringify(sources[d.i][0][d.key]) !== (redo ? d.before : d.after))) {
            // External replacement or monitor profile change. Never overwrite it.
            past = []
            future = []
            return
        }
        const dirty = []
        for (const d of delta) {
            sources[d.i][0][d.key] = JSON.parse(redo ? d.after : d.before)
            const source = sources[d.i][0]
            const owner = source === BarConfig.placement ? BarConfig : source === DockConfig.placement ? DockConfig : source
            if (!dirty.includes(owner)) dirty.push(owner)
        }
        dirty.forEach(owner => owner.save())
        past = redo ? past.concat([delta]) : past.slice(0, -1)
        future = redo ? future.slice(0, -1) : future.concat([delta])
    }
    readonly property Connections gestures: Connections {
        target: WidgetConfig
        function onPlacementStarting() { history.begin() }
        function onPlacementFinished() { history.finish() }
    }
}
