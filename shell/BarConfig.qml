pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    width: 0
    height: 0

    // "islands" | "dynamic" | "monolithic" | "full"
    property string style: "islands"
    property string position: "top"
    property bool globallyEnabled: true
    readonly property PanelPlacement placement: PanelPlacement {
        defaultEdge: root.position
        defaultEnabled: root.globallyEnabled
        onEdited: root.save()
    }
    readonly property string effectivePosition: placement.edge
    readonly property bool effectiveEnabled: placement.shown
    readonly property bool vertical: effectivePosition === "left" || effectivePosition === "right"
    function edgeOn(screen) { return MonitorLayouts.edge(screen, "bar") }
    function setEnabled(v) {
        if (typeof v !== "boolean" || v === effectiveEnabled) return
        if (!placement.setLocal("enabled", v)) globallyEnabled = v
        save()
    }
    readonly property int panelThickness: vertical ? Math.max(64, Math.round(68 * FontConfig.scale))
        : style === "full" ? 44 : 52
    readonly property var positions: [
        { id: "top", label: I18n.t("Сверху", "Top") },
        { id: "bottom", label: I18n.t("Снизу", "Bottom") },
        { id: "left", label: I18n.t("Слева", "Left") },
        { id: "right", label: I18n.t("Справа", "Right") }
    ]
    function sectionLabel(s, isVertical = vertical) {
        return s === "center" ? I18n.t("Центр", "Center")
            : s === "left" ? (isVertical ? I18n.t("Сверху", "Top") : I18n.t("Слева", "Left"))
            : isVertical ? I18n.t("Снизу", "Bottom") : I18n.t("Справа", "Right")
    }
    function validPosition(p) { return p === "top" || p === "bottom" || p === "left" || p === "right" }
    function setPosition(p) {
        if (!validPosition(p) || p === effectivePosition) return
        if (!placement.setLocal("position", p)) position = p
        save()
    }

    readonly property var defaultModuleOrder: ({
        left: ["workspaces", "window", "mpris"],
        center: ["clock"],
        right: ["volume", "sysmon", "updates", "layout", "network", "tray", "power"]
    })
    property var moduleOrder: ({
        left: defaultModuleOrder.left.slice(),
        center: defaultModuleOrder.center.slice(),
        right: defaultModuleOrder.right.slice()
    })
    property var hiddenModules: ([])
    // Уменьшенный стиль: каждый модуль бара — маленький кружок-спиннер.
    property bool compact: false
    property string workspaceStyle: "pills"
    readonly property var workspaceStyles: [
        { id: "pills", label: I18n.t("Капсулы", "Pills") },
        { id: "beads", label: I18n.t("Точки", "Beads") },
        { id: "tabs", label: I18n.t("Вкладки", "Tabs") }
    ]
    function validWorkspaceStyle(id) { return id === "pills" || id === "beads" || id === "tabs" }
    function setWorkspaceStyle(id) {
        if (!validWorkspaceStyle(id) || workspaceStyle === id) return
        workspaceStyle = id
        save()
    }

    readonly property var moduleMeta: ({
        workspaces: { name: I18n.t("Рабочие столы", "Workspaces"), icon: "󰍹" },
        window:     { name: I18n.t("Активное окно", "Active window"),  icon: "󰖯" },
        mpris:      { name: I18n.t("Медиа", "Media"),         icon: "󰎆" },
        clock:      { name: I18n.t("Часы/Погода", "Clock/Weather"),   icon: "󰥔" },
        volume:     { name: I18n.t("Громкость", "Volume"),     icon: "󰕾" },
        sysmon:     { name: I18n.t("Мониторинг", "Monitor"),    icon: "󰍛" },
        updates:    { name: I18n.t("Обновления", "Updates"),    icon: "󰚰" },
        layout:     { name: I18n.t("Раскладка", "Layout"),     icon: "󰌌" },
        network:    { name: I18n.t("Сеть", "Network"),          icon: "󰖩" },
        tray:       { name: I18n.t("Трей", "Tray"),          icon: "󰇙" },
        power:      { name: I18n.t("Питание", "Power"),       icon: "󰐥" }
    })

    readonly property string repoDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, ""))
    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string configDir: configHome + "/quickshell"
    readonly property string configPath: configDir + "/bar-config.json"
    readonly property string defaultConfigPath: repoDir + "/bar-config.default.json"
    readonly property int configVersion: 6

    function cloneOrder(ord) {
        ord = ord || {}
        return {
            left: (ord.left || defaultModuleOrder.left).slice(),
            center: (ord.center || defaultModuleOrder.center).slice(),
            right: (ord.right || defaultModuleOrder.right).slice()
        }
    }

    function ensureModuleOrder() {
        var o = root.moduleOrder || {}
        var changed = false
        var sections = ["left", "center", "right"]
        for (let s = 0; s < sections.length; s++) {
            let sec = sections[s]
            if (!o[sec]) { o[sec] = defaultModuleOrder[sec].slice(); changed = true }
        }
        if (changed) root.moduleOrder = cloneOrder(o)
        return root.moduleOrder
    }

    function isModuleHidden(id) {
        var h = root.hiddenModules || []
        for (let i = 0; i < h.length; i++) if (h[i] === id) return true
        return false
    }

    function visibleOrder(section) {
        ensureModuleOrder()
        var list = (root.moduleOrder[section] || [])
        var out = []
        for (let i = 0; i < list.length; i++) {
            if (!isModuleHidden(list[i])) out.push(list[i])
        }
        return out
    }

    function visualOrder(section) {
        const items = visibleOrder(section)
        return section === "right" ? items.reverse() : items
    }

    function setModuleHidden(id, hidden) {
        var h = (root.hiddenModules || []).slice()
        var idx = h.indexOf(id)
        if (hidden && idx === -1) h.push(id)
        else if (!hidden && idx !== -1) h.splice(idx, 1)
        root.hiddenModules = h
        save()
    }

    // Slot is a gap in the unmodified destination list: 0 before its first item,
    // length after its last. Commit exactly once; a cancelled/no-op drag never saves.
    function reordered(order, id, section, slot) {
        const sections = ["left", "center", "right"]
        if (!order || !sections.includes(section) || !Array.isArray(order[section])
            || !Number.isInteger(slot) || slot < 0 || slot > order[section].length) return null
        const src = sections.find(s => Array.isArray(order[s]) && order[s].includes(id))
        if (!src) return null
        const from = order[src].indexOf(id)
        const to = slot - (src === section && from < slot ? 1 : 0)
        if (src === section && from === to) return null
        const next = cloneOrder(order)
        next[src].splice(from, 1)
        next[section].splice(to, 0, id)
        return next
    }
    function moveModuleAt(id, section, slot) {
        const next = reordered(root.moduleOrder, id, section, slot)
        if (!next) return false
        root.moduleOrder = next
        save()
        return true
    }

    function moveModule(id, direction) {
        ensureModuleOrder()
        var sections = ["left", "center", "right"]
        var sec = "", idx = -1
        for (let s = 0; s < sections.length; s++) {
            let list = root.moduleOrder[sections[s]] || []
            for (let i = 0; i < list.length; i++) {
                if (list[i] === id) { sec = sections[s]; idx = i; break }
            }
            if (sec !== "") break
        }
        if (sec === "" || idx < 0) return
        var arr = (root.moduleOrder[sec] || []).slice()
        var ni = idx + direction
        if (ni < 0 || ni >= arr.length) return
        var tmp = arr[idx]; arr[idx] = arr[ni]; arr[ni] = tmp
        var o = cloneOrder(root.moduleOrder)
        o[sec] = arr
        root.moduleOrder = o
        save()
    }

    function moveModuleToSection(id, targetSection) {
        ensureModuleOrder()
        var sections = ["left", "center", "right"]
        var src = ""
        for (let s = 0; s < sections.length; s++) {
            let list = root.moduleOrder[sections[s]] || []
            for (let i = 0; i < list.length; i++) {
                if (list[i] === id) { src = sections[s]; break }
            }
            if (src !== "") break
        }
        if (src === "" || src === targetSection) return
        var o = cloneOrder(root.moduleOrder)
        var from = o[src]; var idx = from.indexOf(id)
        if (idx === -1) return
        from.splice(idx, 1)
        o[targetSection].push(id)
        root.moduleOrder = o
        save()
    }

    function resetModuleLayout() {
        root.moduleOrder = cloneOrder(defaultModuleOrder)
        root.hiddenModules = []
        save()
    }

    function setStyle(s) {
        root.style = s
        save()
    }

    function setCompact(v) {
        root.compact = v === true
        save()
    }

    property bool _loadedFromDefault: false
    property bool _configSanitized: false

    function loadDefaults() {
        if (defaultCfgFile.preload) defaultCfgFile.reload()
        else defaultCfgFile.preload = true
    }

    function validStyle(s) {
        return s === "islands" || s === "dynamic" || s === "monolithic" || s === "full"
    }

    function normalizeOrder(ord) {
        var out = {}
        var sections = ["left", "center", "right"]
        for (let s = 0; s < sections.length; s++) {
            let sec = sections[s]
            let src = (ord && ord[sec] instanceof Array) ? ord[sec] : []
            let arr = []
            for (let i = 0; i < src.length; i++) {
                let m = src[i]
                if (typeof m === "string" && root.moduleMeta[m] && arr.indexOf(m) === -1) arr.push(m)
            }
            out[sec] = arr
        }
        return out
    }

    function applyConfigText(txt, fromDefault) {
        var text = (txt || "").trim()
        if (text === "") return false
        root._configSanitized = false
        try {
            let obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false
            let v = obj.configVersion !== undefined ? parseInt(obj.configVersion) : 1
            if (isNaN(v) || v < 1) {
                v = 1
                root._configSanitized = true
            }

            root.workspaceStyle = root.validWorkspaceStyle(obj.workspaceStyle) ? obj.workspaceStyle : "pills"
            if (obj.workspaceStyle !== undefined && !root.validWorkspaceStyle(obj.workspaceStyle)) root._configSanitized = true
            root.globallyEnabled = obj.enabled !== false
            root.placement.load(obj)
            root.position = root.validPosition(obj.position) ? obj.position : "top"
            if (obj.position !== undefined && !root.validPosition(obj.position)) root._configSanitized = true
            if (obj.style !== undefined) {
                if (root.validStyle(obj.style)) root.style = obj.style
                else root._configSanitized = true
            }

            if (obj.moduleOrder !== undefined) {
                let raw = (obj.moduleOrder && typeof obj.moduleOrder === "object") ? obj.moduleOrder : {}
                let norm = root.normalizeOrder(raw)
                for (let si = 0; si < 3; si++) {
                    let key = ["left", "center", "right"][si]
                    if (!(raw[key] instanceof Array)) norm[key] = defaultModuleOrder[key].slice()
                }
                if (JSON.stringify(norm) !== JSON.stringify(raw)) root._configSanitized = true
                root.moduleOrder = norm
            }

            if (v < 3) {
                // Миграция v2 → v3: новый модуль активного окна между
                // рабочими столами и медиа.
                let ord = root.cloneOrder(root.moduleOrder)
                let all = [].concat(ord.left, ord.center, ord.right)
                if (all.indexOf("window") === -1) {
                    let pos = ord.left.indexOf("workspaces")
                    if (pos === -1) {
                        let mpos = ord.left.indexOf("mpris")
                        ord.left.splice(mpos === -1 ? 0 : mpos, 0, "window")
                    } else {
                        ord.left.splice(pos + 1, 0, "window")
                    }
                    root.moduleOrder = ord
                }
            }

            if (v < 4) {
                // Миграция v3 → v4: новый модуль обновлений в правой секции.
                let ord4 = root.cloneOrder(root.moduleOrder)
                let all4 = [].concat(ord4.left, ord4.center, ord4.right)
                if (all4.indexOf("updates") === -1) {
                    let upos = ord4.right.indexOf("sysmon")
                    if (upos === -1) ord4.right.push("updates")
                    else ord4.right.splice(upos + 1, 0, "updates")
                    root.moduleOrder = ord4
                }
            }

            if (obj.hiddenModules !== undefined) {
                let hidden = []
                let srcHidden = obj.hiddenModules instanceof Array ? obj.hiddenModules : []
                for (let hi = 0; hi < srcHidden.length; hi++) {
                    let hm = srcHidden[hi]
                    if (typeof hm === "string" && root.moduleMeta[hm] && hidden.indexOf(hm) === -1) hidden.push(hm)
                }
                if (JSON.stringify(hidden) !== JSON.stringify(srcHidden)) root._configSanitized = true
                root.hiddenModules = hidden
            }

            if (obj.compact !== undefined) root.compact = obj.compact === true

            if (fromDefault) {
                root._loadedFromDefault = true
                root.save()
            } else if (v < root.configVersion || root._configSanitized) {
                root.ensureModuleOrder()
                if (!root.hiddenModules) root.hiddenModules = []
                root.save()
            }
            return true
        } catch (e) {
            return false
        }
    }

    FileView {
        id: cfgFile
        path: root.configPath
        preload: true
        watchChanges: true
        atomicWrites: true
        printErrors: false

        onLoaded: {
            var txt = cfgFile.text()
            if (!root.applyConfigText(txt, false)) {
                ConfigGuard.reportBroken("bar-config.json", txt)
                root.loadDefaults()
            } else if (root._configSanitized) {
                ConfigGuard.reportSanitized("bar-config.json")
            }
        }

        onLoadFailed: function(error) {
            root.loadDefaults()
        }

        onFileChanged: cfgFile.reload()
    }

    FileView {
        id: defaultCfgFile
        path: root.defaultConfigPath
        preload: false
        printErrors: false
        onLoaded: { root.applyConfigText(defaultCfgFile.text(), true) }
    }

    function save() {
        cfgFile.setText(JSON.stringify({
            configVersion: root.configVersion,
            style: root.style,
            position: root.position,
            enabled: root.globallyEnabled,
            preferredOutput: root.placement.preferredOutput,
            outputProfiles: root.placement.outputProfiles,
            workspaceStyle: root.workspaceStyle,
            moduleOrder: root.cloneOrder(root.moduleOrder),
            hiddenModules: (root.hiddenModules || []).slice(),
            compact: root.compact === true
        }, null, 2) + "\n")
    }
}
