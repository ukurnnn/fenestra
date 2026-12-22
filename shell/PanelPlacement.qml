pragma ComponentBehavior: Bound
import QtQml
import Quickshell

// One layer surface, one live output. The preferred connector name is kept
// separately from its temporary fallback; unplugging never rewrites settings.
QtObject {
    id: root
    required property string defaultEdge
    required property bool defaultEnabled
    property int defaultSize: 0 // 0 on the bar
    property var fallbackScreen: null
    property string preferredOutput: ""
    property var outputProfiles: ({})
    readonly property var screens: Quickshell.screens
    readonly property var screen: {
        const list = screens
        if (!list.length) return null
        const fixed = preferredOutput ? list.find(s => s.name === preferredOutput) : null
        return fixed ?? (list.includes(fallbackScreen) ? fallbackScreen : list[0])
    }
    readonly property string name: screen?.name ?? ""
    // When Qt loses an output it can migrate the existing native window to
    // another screen before layer-shell gets its close event. Unmap before
    // showing on the destination so the compositor configures a fresh layer
    // surface instead of retaining a regular-window fallback geometry.
    property bool remapping: false
    property bool initialized: false
    readonly property Timer remap: Timer {
        interval: 50
        onTriggered: root.remapping = false
    }
    Component.onCompleted: initialized = true
    onNameChanged: if (initialized) {
        remapping = true
        remap.restart()
    }
    readonly property bool onFallback: !!preferredOutput && preferredOutput !== name
    readonly property var profile: Object.prototype.hasOwnProperty.call(outputProfiles, name)
        ? outputProfiles[name] : null
    readonly property string edge: profile?.position ?? defaultEdge
    readonly property bool shown: profile?.enabled ?? defaultEnabled
    readonly property int size: profile?.iconSize ?? defaultSize
    signal edited()

    function validName(key) {
        return typeof key === "string" && key.length > 0 && key.length <= 128
            && key.trim() === key && !/[\x00-\x1f\x7f]/.test(key)
            && !["__proto__", "constructor", "prototype"].includes(key)
    }
    function validEdge(edge) { return ["top", "bottom", "left", "right"].includes(edge) }
    function load(config) {
        const clean = {}
        const raw = config.outputProfiles
        if (raw && typeof raw === "object" && !Array.isArray(raw)) {
            for (const key of Object.keys(raw)) {
                if (Object.keys(clean).length >= 64) break
                const src = raw[key]
                if (!validName(key) || !src || typeof src !== "object" || Array.isArray(src)) continue
                const item = {}
                if (validEdge(src.position)) item.position = src.position
                if (typeof src.enabled === "boolean") item.enabled = src.enabled
                if (defaultSize > 0 && Number.isInteger(src.iconSize) && src.iconSize >= 24 && src.iconSize <= 56)
                    item.iconSize = src.iconSize
                if (Object.keys(item).length) clean[key] = item
            }
        }
        // Keep bindings on file watchers quiet when nothing actually changed.
        if (JSON.stringify(clean) !== JSON.stringify(outputProfiles)) outputProfiles = clean
        preferredOutput = validName(config.preferredOutput) ? config.preferredOutput : ""
    }
    function choose(key) {
        if ((key !== "" && !validName(key)) || key === preferredOutput) return
        preferredOutput = key
        edited()
    }
    function personalize(enable) {
        if (!validName(name) || !!profile === enable) return
        const next = Object.assign({}, outputProfiles)
        if (enable) {
            if (Object.keys(next).length >= 64) return
            next[name] = { position: defaultEdge, enabled: defaultEnabled }
            if (defaultSize > 0) next[name].iconSize = defaultSize
        } else {
            delete next[name]
        }
        outputProfiles = next
        edited()
    }
    // Called after the owning config has validated the setting. The owner
    // saves the entire config exactly once after changing a local/global value.
    function setLocal(key, value) {
        if (!profile) return false
        const next = Object.assign({}, outputProfiles)
        const item = Object.assign({}, profile)
        item[key] = value
        next[name] = item
        outputProfiles = next
        return true
    }
    function onScreen(other) { return !!other && !!screen && other.name === name }
}
