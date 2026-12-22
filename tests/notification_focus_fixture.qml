import QtQuick
import QtQuick.Controls
import Quickshell
import "../shell"
import "../shell/controlcenter"

ShellRoot {
    id: harness
    function findIn(node, name) {
        if (!node) return null
        if (node.objectName === name) return node
        for (const child of node.children || []) {
            const found = findIn(child, name)
            if (found) return found
        }
        return null
    }
    function check(ok, label) { console.log(ok ? "PASS:" : "FAIL:", label) }
    ApplicationWindow {
        id: window
        width: 580; height: 600; visible: true
        CCNotificationsPage { id: page; cc: controller }
    }
    QtObject {
        id: controller
        readonly property bool visible: window.visible
        property string currentPage: "notifications"
        property string navZone: "content"
        property int contentFocusIndex: 5
        property var activePage: page
    }
    Timer {
        id: finish
        interval: 180
        onTriggered: Qt.quit()
    }
    Timer {
        property int step: 0
        interval: 25; running: true; repeat: true
        onTriggered: {
            const n = NotificationService
            if (!n.isMuted("Legacy")) return
            if (step === 0) {
                harness.check(!n.dnd && !n.privateBanners && !n.focusRules.length, "v2 migrated with focus off")
                page.gridNavigation.itemAt(5).clicked()
                step++
                return
            }
            const overlay = window.contentItem.Overlay.overlay
            const cond = harness.findIn(overlay, "focusCondition")
            const field = harness.findIn(overlay, "focusValue")
            const effect = harness.findIn(overlay, "focusEffect")
            const save = harness.findIn(overlay, "focusSave")
            if (!cond || !field || !effect || !save) return
            harness.check(cond.visible && field.visible && effect.visible && save.visible, "actual modal controls loaded")
            cond.currentIndex = 1; field.text = " work "; effect.currentIndex = 1; save.click()
            harness.check(n.focusRules.length === 1 && n.focusRules[0].value === "work" && n.focusRules[0].action === "private", "saved form")
            harness.check(n.editRule(null, "workspace", "work", "private", true) === "duplicate", "duplicate refused")
            harness.check(n.editRule(null, "bluetooth", "invalid", "dnd", true) === "invalid" &&
                          n.editRule(null, "command", "never run", "private", true) === "invalid" &&
                          n.editRule(null, "app", "demo", "launch", true) === "invalid" &&
                          n.editRule(null, "app", "demo", "dnd", "yes") === "invalid", "invalid values and actions refused")
            harness.check(n.editRule(null, "app", "meeting", "dnd", true) === "ok", "added optional dnd")
            n.addNotification({appName: "Fixture", summary: "PRIVATE FIXTURE BODY"})
            NiriService.setWindows([{id: 4, app_id: "meeting"}])
            NiriService.allWorkspaces = [{is_focused: true, name: "work"}]
            harness.check(n.dnd && !n.manualDnd && n.privateBanners && n.popups.length === 0 && n.history.length === 1, "overlap hides existing popups")
            NiriService.setWindows([{id: 4, app_id: "meeting2"}])
            harness.check(!n.dnd && n.privateBanners && !n.popups.length, "exact conditional restore without replay")
            n.setManualDnd(true)
            NiriService.allWorkspaces = [{is_focused: false, name: "work"}]
            harness.check(n.dnd && !n.privateBanners, "manual dnd retained")
            n.setManualDnd(false)
            const old = n.focusRules[1]
            harness.check(n.editRule(old, "bluetooth", "aa:bb:cc:dd:ee:ff", "dnd", false) === "ok" &&
                          n.focusRules[1].value === "AA:BB:CC:DD:EE:FF" && !n.focusRules[1].enabled, "edit canonical and disabled")
            harness.check(n.editRule(old, "app", "old", "dnd", true) === "missing", "stale edit rejected")
            const gone = n.focusRules[1]; n.removeRule(gone)
            harness.check(n.focusRules.length === 1, "remove rule")
            n.dismissAll()
            let calls = 0
            n.addNotification({appName: "Fixture", summary: "private", actions: [{identifier: "open", text: "Open", invoke: () => { calls++ }}, {identifier: "noop", text: "Broken"}]})
            const row = n.history[0]
            const keyboardAction = page.gridNavigation.itemAt(6 + 2 + 1)
            harness.check(row.actions.length === 1 && keyboardAction && keyboardAction.Accessible.name === "Open", "supported action is keyboard reachable")
            if (keyboardAction) keyboardAction.activate()
            harness.check(calls === 1 && !n.history.length, "action invoked once")
            n.addNotification({appName:"Fixture", summary:"same", actions:[{identifier:"obsolete",text:"Obsolete",invoke:()=>{calls++}}]})
            n.addNotification({appName:"Fixture", summary:"same", actions:[]})
            harness.check(!n.history[0].actions.length && !n.invokeAction(n.history[0].id, "obsolete") && calls === 1 && n.history[0].count === 2, "duplicate cannot resurrect action")
            stop(); finish.start()
        }
    }
}
