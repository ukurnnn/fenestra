"""Modal keyboard, geometry and lifetime checks on a disposable layer-shell seat."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display


CENTER = """
    TestEvent { id: dialogKeys }
    IpcHandler {
        target: "dialogqa"
        function scaleUp(): void { FontConfig.setScale(1.5) }
        function open(which: string): void {
            if (which === "schedule") root.openNotifScheduleDialog()
            if (which === "hidden") root.openWifiDialog("hidden", "")
            if (which === "import" || which === "reset") root.openSettingsDialog(which)
            if (which === "rules") root.gridNavigation.itemAt(5).clicked()
        }
        function key(name: string): bool {
            const code = {tab: Qt.Key_Tab, back: Qt.Key_Backtab, enter: Qt.Key_Return, esc: Qt.Key_Escape}[name]
            return dialogKeys.keyClick(code, name === "back" ? Qt.ShiftModifier : Qt.NoModifier, 0)
        }
        function rulesVisible(): bool {
            return !!pageRepeater.itemAt(root.pageIndex("notifications"))?.item?.qaRules?.visible
        }
        function outside(): bool {
            return dialogKeys.mouseClick(root.contentItem, 2, 2, Qt.LeftButton, Qt.NoModifier, 0)
        }
        function state(): string {
            const win = root.contentItem.Window.window
            const a = win?.activeFocusItem
            const dlg = root.wifiDialogOpen ? wifiDialogCard : root.settingsDialogMode ? settingsDialogCard : notifScheduleDialogCard
            const view = root.wifiDialogOpen ? dialogCol : root.settingsDialogMode ? settingsDialogCol : notifSchedCol
            const rect = dlg.mapToItem(root.contentItem, 0, 0, dlg.width, dlg.height)
            const pos = a ? a.mapToItem(view, 0, 0, a.width, a.height) : null
            return JSON.stringify({page: root.currentPage, shown: root.visible, ready: root.activeLoader.reveal === 1 && !!root.gridNavigation,
                wifi: root.wifiDialogOpen, settings: root.settingsDialogMode, schedule: root.notifScheduleDialogOpen,
                focus: a === hiddenSsidField ? "ssid" : a === passwordField ? "password" : a === notifStartField ? "start"
                     : a === notifEndField ? "end" : a === importPathField ? "path" : a === keyHandler ? "nav" : a?.objectName || "",
                error: root.wifiDialogError, scale: FontConfig.scale, viewport: [view.width, view.height],
                fit: rect.x >= -1 && rect.y >= -1 && rect.x + rect.width <= root.width + 1 && rect.y + rect.height <= root.height + 1,
                inView: !!pos && pos.y >= -1 && pos.y + pos.height <= view.height + 1, overflow: view.contentHeight > view.height})
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and Quickshell")
class PopupDialogsTests(unittest.TestCase):
    def setUp(self):
        self.shell = display.BarEdgesTests("runTest")
        self.addCleanup(self.shell.doCleanups)
        self.shell.setUp()
        self.shell.use_fixture_stream()
        cc = Path(self.shell.shell).parent / "ControlCenter.qml"
        display.inject(cc, "import QtQuick\n", "import QtTest\n")
        display.inject(cc, "    id: root\n", CENTER)
        folder = cc.parent / "controlcenter"
        display.inject(folder / "CCNotificationsPage.qml", "    id: pageNotif\n",
                       "    readonly property var qaRules: focusDialog.item\n")

    def state(self):
        return json.loads(self.shell.call("state", target="dialogqa"))

    def page(self, name):
        self.shell.call("open", name, target="controlcenter")
        display.until(self.state, lambda s: s["shown"] and s["ready"] and s["page"] == name, "real center page " + name)
        self.shell.call("scaleUp", target="dialogqa")

    def check_focus(self, name):
        return display.until(self.state, lambda s: s["focus"] == name and s["scale"] == 1.5, "focus " + name)

    def key(self, name):
        self.assertEqual(self.shell.call("key", name, target="dialogqa"), "true")

    def test_schedule_tab_wraps_through_actions_and_escape_returns_to_center(self):
        with self.shell.shell_session():
            self.page("notifications")
            self.shell.call("open", "schedule", target="dialogqa")
            self.assertTrue(self.check_focus("start")["fit"])
            for key, focus in (("back", "scheduleSave"), ("tab", "start"), ("tab", "end"),
                               ("tab", "scheduleCancel"), ("tab", "scheduleSave")):
                self.key(key)
                self.assertTrue(self.check_focus(focus)["inView"])
            self.key("esc")
            state = self.check_focus("nav")
            self.assertTrue(state["shown"])
            self.assertFalse(state["schedule"])

    def test_outside_and_default_reset_never_dismiss_the_center_or_confirm(self):
        with self.shell.shell_session():
            self.page("general")
            self.shell.call("open", "import", target="dialogqa")
            self.check_focus("path")
            self.assertEqual(self.shell.call("outside", target="dialogqa"), "true")
            display.until(self.state, lambda s: s["shown"] and not s["settings"] and s["focus"] == "nav", "only editor closes")
            self.shell.call("open", "reset", target="dialogqa")
            self.assertTrue(self.check_focus("settingsCancel")["fit"])
            self.key("enter")
            self.assertTrue(self.check_focus("nav")["shown"])
            self.assertEqual(self.state()["settings"], "")

    def test_focus_rules_close_with_their_page_and_do_not_reappear(self):
        with self.shell.shell_session():
            self.page("notifications")
            read = lambda: self.shell.call("rulesVisible", target="dialogqa")
            self.shell.call("open", "rules", target="dialogqa")  # actual settings tile
            display.until(read, lambda value: value == "true", "Focus rules modal opens")
            self.shell.call("open", "audio", target="controlcenter")
            display.until(read, lambda value: value == "false", "leaving the page dismisses its modal")
            self.page("notifications")
            self.assertEqual(read(), "false")
            self.shell.call("open", "rules", target="dialogqa")
            display.until(read, lambda value: value == "true", "immediate reopen")
            self.shell.call("toggle", target="controlcenter")
            self.page("notifications")
            self.assertEqual(read(), "false")

    def test_hidden_wifi_validation_and_reopening(self):
        with self.shell.shell_session():
            self.page("network")
            self.shell.call("open", "hidden", target="dialogqa")
            self.assertTrue(self.check_focus("ssid")["fit"])
            self.key("enter")  # intentionally empty: no network command is issued
            display.until(self.state, lambda s: s["wifi"] and s["error"], "validation without a connection")
            for name in ("password", "wifiCancel", "wifiConnect", "ssid"):
                self.key("tab")
                self.assertTrue(self.check_focus(name)["inView"])
            self.key("esc")
            self.check_focus("nav")
            self.shell.call("open", "hidden", target="dialogqa")
            self.assertFalse(self.check_focus("ssid")["error"])


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
