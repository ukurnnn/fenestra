pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    width: 0
    height: 0

    // "islands" | "monolithic" | "full"
    property string style: "islands"

    readonly property var defaultModuleOrder: ({
        left: ["workspaces", "mpris"],
        center: ["clock"],
        right: ["volume", "sysmon", "layout", "network", "tray", "power"]
    })
    property var moduleOrder: ({
        left: defaultModuleOrder.left.slice(),
        center: defaultModuleOrder.center.slice(),
        right: defaultModuleOrder.right.slice()
    })
    property var hiddenModules: ([])

    readonly property var moduleMeta: ({
        workspaces: { name: "Рабочие столы", icon: "󰍹" },
        mpris:      { name: "Медиа",         icon: "󰎆" },
        clock:      { name: "Часы/Погода",   icon: "󰥔" },
        volume:     { name: "Громкость",     icon: "󰕾" },
        sysmon:     { name: "Мониторинг",    icon: "󰍛" },
        layout:     { name: "Раскладка",     icon: "󰌌" },
        network:    { name: "Сеть",          icon: "󰖩" },
        tray:       { name: "Трей",          icon: "󰇙" },
        power:      { name: "Питание",       icon: "󰐥" }
    })

    readonly property string repoDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")
    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string configDir: configHome + "/quickshell"
    readonly property string configPath: configDir + "/bar-config.json"
    readonly property string defaultConfigPath: repoDir + "/bar-config.default.json"
    readonly property int configVersion: 2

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
        for (var s = 0; s < sections.length; s++) {
            var sec = sections[s]
            if (!o[sec]) { o[sec] = defaultModuleOrder[sec].slice(); changed = true }
        }
        if (changed) root.moduleOrder = cloneOrder(o)
        return root.moduleOrder
    }

    function isModuleHidden(id) {
        var h = root.hiddenModules || []
        for (var i = 0; i < h.length; i++) if (h[i] === id) return true
        return false
    }

    function visibleOrder(section) {
        ensureModuleOrder()
        var list = (root.moduleOrder[section] || [])
        var out = []
        for (var i = 0; i < list.length; i++) {
            if (!isModuleHidden(list[i])) out.push(list[i])
        }
        return out
    }

    function setModuleHidden(id, hidden) {
        var h = (root.hiddenModules || []).slice()
        var idx = h.indexOf(id)
        if (hidden && idx === -1) h.push(id)
        else if (!hidden && idx !== -1) h.splice(idx, 1)
        root.hiddenModules = h
        save()
    }

    function moveModule(id, direction) {
        ensureModuleOrder()
        var sections = ["left", "center", "right"]
        var sec = "", idx = -1
        for (var s = 0; s < sections.length; s++) {
            var list = root.moduleOrder[sections[s]] || []
            for (var i = 0; i < list.length; i++) {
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
        for (var s = 0; s < sections.length; s++) {
            var list = root.moduleOrder[sections[s]] || []
            for (var i = 0; i < list.length; i++) {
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

    property bool _loadedFromDefault: false

    function applyConfigText(txt, fromDefault) {
        var text = (txt || "").trim()
        if (text === "") return false
        try {
            var obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false
            var v = obj.configVersion !== undefined ? parseInt(obj.configVersion) : 1
            if (isNaN(v) || v < 1) v = 1

            if (obj.style) root.style = obj.style
            if (obj.moduleOrder) root.moduleOrder = root.cloneOrder(obj.moduleOrder)
            if (obj.hiddenModules && obj.hiddenModules.length !== undefined) root.hiddenModules = obj.hiddenModules

            if (fromDefault) {
                root._loadedFromDefault = true
                root.save()
            } else if (v < 2) {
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
        printErrors: false

        onLoaded: {
            if (!root.applyConfigText(cfgFile.text(), false))
                defaultCfgFile.reload()
        }

        onLoadFailed: function(error) {
            defaultCfgFile.reload()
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

    Process {
        id: saveProc
        command: ["bash", "-c", "true"]
        running: false
    }

    function save() {
        try {
            var obj = {
                configVersion: root.configVersion,
                style: root.style,
                moduleOrder: root.cloneOrder(root.moduleOrder),
                hiddenModules: (root.hiddenModules || []).slice()
            }
            var json = JSON.stringify(obj).replace(/'/g, "'\\''")
            var dir = root.configDir.replace(/'/g, "'\\''")
            var path = root.configPath.replace(/'/g, "'\\''")
            saveProc.command = ["bash", "-lc", "mkdir -p '" + dir + "' && printf '%s' '" + json + "' > '" + path + "'"]
            saveProc.running = true
        } catch (e) {
        }
    }
}
