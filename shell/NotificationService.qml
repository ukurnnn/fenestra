pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    width: 0
    height: 0

    property var history: []
    property var popups: []
    property int nextId: 1
    property int maxHistory: 50
    property int popupTimeoutMs: 5000

    // Настройки DND. dnd — эффективное состояние (вручную или по расписанию),
    // manualDnd хранит ручной переключатель отдельно.
    property bool manualDnd: false
    property bool scheduleEnabled: false
    property string scheduleStart: "22:00"
    property string scheduleEnd: "08:00"
    property bool allowUrgent: false
    property bool scheduleActive: false
    // Optional, transient focus rules. Never persist them as the manual switch.
    readonly property string focusApp: Quickshell.env("FENESTRA_FOCUS_APP") || ""
    readonly property string focusWorkspace: Quickshell.env("FENESTRA_FOCUS_WORKSPACE") || ""
    readonly property string focusMonitor: Quickshell.env("FENESTRA_FOCUS_MONITOR") || ""
    readonly property string focusDevice: Quickshell.env("FENESTRA_FOCUS_BLUETOOTH") || ""
    readonly property string focusPower: Quickshell.env("FENESTRA_FOCUS_POWER") || ""
    readonly property string focusReason: {
        if (focusApp && NiriService.windows.some(w => w.app_id === focusApp)) return focusApp
        if (focusWorkspace && NiriService.allWorkspaces.some(w => w.is_focused && w.name === focusWorkspace))
            return focusWorkspace
        if (focusMonitor && Quickshell.screens.some(s => s.name === focusMonitor)) return focusMonitor
        if (focusDevice && BluetoothService.powered &&
            BluetoothService.devices.some(d => d.connected && d.mac === focusDevice)) return "Bluetooth"
        if (focusPower && PowerProfileService.current === focusPower) return focusPower
        return ""
    }
    readonly property bool dnd: manualDnd || scheduleActive || focusReason !== ""

    readonly property string repoDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")
    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string configDir: configHome + "/quickshell"
    readonly property string configPath: configDir + "/notification-config.json"
    readonly property string defaultConfigPath: repoDir + "/notification-config.default.json"
    readonly property int configVersion: 2
    property var mutedApps: []

    function isMuted(appName) {
        return root.mutedApps.indexOf(appName) !== -1
    }

    function toggleAppMute(appName) {
        if (typeof appName !== "string" || !appName.trim()) return
        root.mutedApps = root.isMuted(appName)
            ? root.mutedApps.filter(name => name !== appName)
            : root.mutedApps.concat([appName])
        root.save()
    }

    onMutedAppsChanged: {
        root.popups = root.popups.filter(item => !root.isMuted(item.appName))
    }

    function validTime(t) {
        return typeof t === "string" && /^([01][0-9]|2[0-3]):[0-5][0-9]$/.test(t)
    }

    function parseMinutes(t) {
        if (!root.validTime(t)) return -1
        var parts = t.split(":")
        return parseInt(parts[0], 10) * 60 + parseInt(parts[1], 10)
    }

    function inSchedule(now) {
        if (!root.scheduleEnabled) return false
        var a = root.parseMinutes(root.scheduleStart)
        var b = root.parseMinutes(root.scheduleEnd)
        if (a < 0 || b < 0 || a === b) return false
        var t = now.getHours() * 60 + now.getMinutes()
        if (a < b) return t >= a && t < b
        return t >= a || t < b
    }

    function msUntilNextBoundary(now) {
        var a = root.parseMinutes(root.scheduleStart)
        var b = root.parseMinutes(root.scheduleEnd)
        if (a < 0 || b < 0 || a === b) return 0
        var cur = now.getHours() * 60 + now.getMinutes()
        var msInMinute = now.getSeconds() * 1000 + now.getMilliseconds()
        var best = -1
        var bounds = [a, b]
        for (let i = 0; i < bounds.length; i++) {
            let diff = bounds[i] - cur
            if (diff <= 0) diff += 1440
            let ms = diff * 60000 - msInMinute
            if (ms <= 0) ms += 86400000
            if (best < 0 || ms < best) best = ms
        }
        return best > 0 ? best : 60000
    }

    function reschedule() {
        var now = new Date()
        root.scheduleActive = root.inSchedule(now)
        if (!root.scheduleEnabled) {
            scheduleTimer.stop()
            return
        }
        var ms = root.msUntilNextBoundary(now)
        if (ms <= 0) {
            scheduleTimer.stop()
            return
        }
        scheduleTimer.interval = ms
        scheduleTimer.restart()
    }

    Timer {
        id: scheduleTimer
        repeat: false
        onTriggered: root.reschedule()
    }

    function isDndNow() {
        return root.manualDnd || root.focusReason !== "" || root.inSchedule(new Date())
    }

    // Группировка истории по приложениям в порядке последнего уведомления.
    readonly property var groupedHistory: {
        var h = root.history || []
        var groups = []
        var map = Object.create(null)
        for (let i = 0; i < h.length; i++) {
            let it = h[i]
            if (!it) continue
            let name = String(it.appName || I18n.t("Приложение", "Application"))
            let g = map[name]
            if (!g) {
                g = { appName: name, items: [], count: 0 }
                map[name] = g
                groups.push(g)
            }
            g.items.push(it)
            g.count += Number(it.count || 1)
        }
        return groups
    }

    // Плоская модель для отрисовки: заголовок приложения + его уведомления.
    readonly property var displayItems: {
        var out = []
        var groups = root.groupedHistory || []
        for (let i = 0; i < groups.length; i++) {
            let g = groups[i]
            out.push({ kind: "header", appName: g.appName, count: g.count, items: g.items.length, key: "h:" + g.appName })
            for (let j = 0; j < g.items.length; j++) {
                out.push({ kind: "item", item: g.items[j], key: "i:" + g.items[j].id })
            }
        }
        // Keep the unmute control accessible after clearing history or restarting.
        for (const name of root.mutedApps) {
            if (!groups.some(group => group.appName === name))
                out.push({ kind: "header", appName: name, count: 0, items: 0, key: "h:" + name })
        }
        return out
    }

    function _emit() { history = history.slice(); popups = popups.slice() }

    function normalizeActions(actions) {
        var out = []
        if (!actions) return out
        var arr = []
        if (actions.length !== undefined) {
            for (let k = 0; k < actions.length; k++) arr.push(actions[k])
        } else if (actions.forEach) {
            try { actions.forEach(function(a) { arr.push(a) }) } catch (e) {}
        }
        for (let i = 0; i < arr.length; i++) {
            let a = arr[i]
            if (!a) continue
            let id = a.identifier !== undefined ? a.identifier : (a.id !== undefined ? a.id : "")
            let text = a.text !== undefined ? a.text : (a.label !== undefined ? a.label : String(id))
            if (id === "" || text === "") continue
            out.push({ identifier: String(id), text: String(text), _obj: a })
        }
        return out
    }

    function addNotification(notif) {
        var app = (notif && notif.appName) ? String(notif.appName) : I18n.t("Приложение", "Application")
        var summary = (notif && notif.summary) ? String(notif.summary) : ""
        var body = (notif && notif.body) ? String(notif.body) : ""
        var urgency = Number((notif && notif.urgency !== undefined) ? notif.urgency : 1)
        if (isNaN(urgency)) urgency = 1
        var actions = normalizeActions(notif ? notif.actions : null)
        var image = (notif && notif.image) ? String(notif.image) : ""
        var preview = !!(notif && notif.preview === true && image !== "")
        var now = Date.now()

        // В DND история всё равно пополняется (чтобы не терять уведомления),
        // всплывающие карточки подавляются. Срочные (urgency=2) пропускаются,
        // только если это разрешено настройкой.
        var dndNow = root.isDndNow()
        var allowPopup = !root.isMuted(app) && (!dndNow || (root.allowUrgent && urgency === 2))

        for (let i = 0; i < history.length; i++) {
            let it = history[i]
            if (it.appName === app && it.summary === summary && it.body === body) {
                it.timestamp = new Date()
                it.count = (it.count || 1) + 1
                it.urgency = urgency
                it.actions = actions.length ? actions : it.actions
                if (image !== "") it.image = image
                if (preview) it.preview = true
                it.expiresAt = now + timeoutFor(urgency)
                history.splice(i, 1)
                history.unshift(it)
                if (allowPopup) syncPopup(it)
                _emit()
                return
            }
        }

        var item = {
            id: root.nextId++,
            appName: app, summary: summary, body: body,
            urgency: urgency, timestamp: new Date(),
            actions: actions, count: 1,
            image: image, preview: preview,
            expiresAt: now + timeoutFor(urgency)
        }
        history.unshift(item)
        while (history.length > root.maxHistory) history.pop()
        if (allowPopup) {
            popups.unshift(item)
            while (popups.length > 5) popups.pop()
        }
        _emit()
    }

    function timeoutFor(urgency) {
        if (urgency === 2) return 8000
        return root.popupTimeoutMs
    }

    function syncPopup(item) {
        for (let i = 0; i < popups.length; i++) {
            if (popups[i].id === item.id) { popups[i] = item; return }
        }
        popups.unshift(item)
        while (popups.length > 5) popups.pop()
    }

    function dismissPopup(id) {
        var idx = -1
        for (let i = 0; i < popups.length; i++) if (popups[i].id === id) { idx = i; break }
        if (idx >= 0) { popups.splice(idx, 1); _emit() }
    }

    function expirePopups() {
        var now = Date.now()
        var changed = false
        for (let i = popups.length - 1; i >= 0; i--) {
            let p = popups[i]
            if (p && p.expiresAt && now >= p.expiresAt) { popups.splice(i, 1); changed = true }
        }
        if (changed) _emit()
    }

    function dismiss(id) {
        var idx = -1
        for (let i = 0; i < history.length; i++) if (history[i].id === id) { idx = i; break }
        if (idx >= 0) history.splice(idx, 1)
        dismissPopup(id)
        _emit()
    }

    function dismissApp(appName) {
        var changed = false
        for (let i = history.length - 1; i >= 0; i--) {
            if (history[i].appName === appName) { history.splice(i, 1); changed = true }
        }
        for (let j = popups.length - 1; j >= 0; j--) {
            if (popups[j].appName === appName) { popups.splice(j, 1); changed = true }
        }
        if (changed) _emit()
    }

    function dismissAll() { history = []; popups = [] }

    function invokeAction(id, actionId) {
        for (let i = 0; i < history.length; i++) {
            let it = history[i]
            if (it.id !== id) continue
            let acts = it.actions || []
            for (let j = 0; j < acts.length; j++) {
                let a = acts[j]
                if (String(a.identifier) !== String(actionId)) continue
                let obj = a._obj
                try {
                    if (obj && obj.invoke) obj.invoke()
                    else if (obj && obj.trigger) obj.trigger()
                } catch (e) {}
                dismiss(id)
                return
            }
        }
    }

    function toggleDnd() { root.setManualDnd(!root.manualDnd) }
    function setManualDnd(v) {
        root.manualDnd = v === true
        root.save()
    }
    function setScheduleEnabled(v) {
        root.scheduleEnabled = v === true
        root.reschedule()
        root.save()
    }
    function setAllowUrgent(v) {
        root.allowUrgent = v === true
        root.save()
    }
    function setScheduleRange(start, end) {
        if (!root.validTime(start) || !root.validTime(end) || start === end) return false
        root.scheduleStart = start
        root.scheduleEnd = end
        root.reschedule()
        root.save()
        return true
    }

    property bool _configSanitized: false

    function applyConfigText(txt, fromDefault) {
        var text = (txt || "").trim()
        if (text === "") return false
        root._configSanitized = false
        try {
            let obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false

            let v = obj.configVersion !== undefined ? parseInt(obj.configVersion) : 1
            if (isNaN(v) || v < 1) { v = 1; root._configSanitized = true }

            if (typeof obj.manualDnd === "boolean") root.manualDnd = obj.manualDnd
            else if (obj.manualDnd !== undefined) root._configSanitized = true
            if (typeof obj.scheduleEnabled === "boolean") root.scheduleEnabled = obj.scheduleEnabled
            else if (obj.scheduleEnabled !== undefined) root._configSanitized = true
            if (typeof obj.allowUrgent === "boolean") root.allowUrgent = obj.allowUrgent
            else if (obj.allowUrgent !== undefined) root._configSanitized = true

            let muted = []
            if (Array.isArray(obj.mutedApps)) {
                for (const name of obj.mutedApps) {
                    if (typeof name === "string" && name.trim() && muted.indexOf(name) < 0)
                        muted.push(name)
                    else root._configSanitized = true
                }
            } else if (obj.mutedApps !== undefined) root._configSanitized = true
            root.mutedApps = muted

            let st = root.scheduleStart
            let en = root.scheduleEnd
            if (root.validTime(obj.scheduleStart)) st = obj.scheduleStart
            else if (obj.scheduleStart !== undefined) root._configSanitized = true
            if (root.validTime(obj.scheduleEnd)) en = obj.scheduleEnd
            else if (obj.scheduleEnd !== undefined) root._configSanitized = true
            if (st === en) {
                st = "22:00"
                en = "08:00"
                root._configSanitized = true
            }
            root.scheduleStart = st
            root.scheduleEnd = en

            root.reschedule()
            if (fromDefault || v < root.configVersion || root._configSanitized) root.save()
            return true
        } catch (e) {
            return false
        }
    }

    function loadDefaults() {
        // У FileView с preload:false один reload() не запускает чтение —
        // включаем preload, чтобы дефолтный файл реально загрузился.
        if (defaultCfgFile.preload) defaultCfgFile.reload()
        else defaultCfgFile.preload = true
    }

    FileView {
        id: cfgFile
        atomicWrites: true
        onSaveFailed: error => console.warn("Cannot save notification-config.json", error)
        path: root.configPath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            var txt = cfgFile.text().trim()
            if (!root.applyConfigText(txt, false)) {
                ConfigGuard.reportBroken("notification-config.json", txt)
                root.loadDefaults()
            } else if (root._configSanitized) {
                ConfigGuard.reportSanitized("notification-config.json")
            }
        }
        onLoadFailed: ensureDir.running = true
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
        id: ensureDir
        command: ["mkdir", "-p", root.configDir]
        onExited: root.loadDefaults()
    }

    function save() {
        cfgFile.setText(JSON.stringify({
            configVersion: root.configVersion,
            manualDnd: root.manualDnd,
            scheduleEnabled: root.scheduleEnabled,
            scheduleStart: root.scheduleStart,
            scheduleEnd: root.scheduleEnd,
            allowUrgent: root.allowUrgent,
            mutedApps: root.mutedApps
        }, null, 2) + "\n")
    }

    Component.onCompleted: root.reschedule()
}
