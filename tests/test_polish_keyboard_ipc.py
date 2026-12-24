"""Keyboard focus and empty/disabled launcher rows in the real layer-shell UI."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import unittest

import test_bar_edges_ipc as display

# CI sends real Wayland virtual-keyboard events with wtype. Niri can also use
# QtTest's synthesized events inside this one disposable client when it lacks
# the virtual-keyboard protocol. Neither route touches the login seat.
INPUT = """
    TestEvent { id: qaKeys }
    IpcHandler {
        target: "qaInput"
        function clickClockSlider(): bool {
            const row = controlCenter.activePage?.qaClockRow?.()
            const slider = row?.children.find(c => c instanceof Slider)
            return !!slider && qaKeys.mouseClick(slider, slider.width / 2, slider.height / 2, Qt.LeftButton, Qt.NoModifier, 0)
        }
        function key(name: string): bool {
            const code = {escape: Qt.Key_Escape, enter: Qt.Key_Return, down: Qt.Key_Down, right: Qt.Key_Right}[name]
            return qaKeys.keyClick(code, Qt.NoModifier, 0)
        }
    }
"""
CENTER = """
    IpcHandler {
        target: "keyqa"
        function widgetState(): string {
            const row = root.activePage?.qaClockRow?.()
            const slider = row?.children.find(c => c instanceof Slider)
            return JSON.stringify({ready: !!slider && keyHandler.activeFocus && root.activeLoader.reveal === 1, focused: root.gridNavigation?.itemAt(root.contentFocusIndex)?.objectName ?? "", keepsFocus: !!slider && slider.focusPolicy === Qt.NoFocus,
                                   scale: WidgetConfig.clockScale})
        }
        function notificationFixture(): void {
            NotificationService.addNotification({appName: "QA target", summary: "First"})
            NotificationService.addNotification({appName: "QA target", summary: "Second"})
            NotificationService.addNotification({appName: "QA control", summary: "Must remain"})
        }
        function noticeCounts(): string {
            const count = (rows, app) => rows.filter(n => n.appName === app).length
            return JSON.stringify([count(NotificationService.history, "QA target"),
                                   count(NotificationService.history, "QA control"),
                                   count(NotificationService.popups, "QA target")])
        }
        function clearExample(): bool {
            // Dependency warnings and other groups may precede the fixture.
            // Find the actual group's clear button, not a fixed visual index.
            const grid = root.gridNavigation
            for (let i = 0; grid && i < grid.count; ++i) {
                const row = grid.itemAt(i)
                if (row?.modelData?.kind !== "header" || row.modelData.appName !== "QA target") continue
                const item = row.clearControl
                if (!item?.visible || item.Accessible.role !== Accessible.Button ||
                    !item.Accessible.name.includes("QA target")) return false
                item.Accessible.pressAction()
                return true
            }
            return false
        }
        function state(): string {
            return JSON.stringify({page: root.currentPage, query: root.searchQuery,
                search: searchInput.activeFocus, navigation: keyHandler.activeFocus, shown: root.visible})
        }
    }
"""
LAUNCHER = """
    IpcHandler {
        target: "launcherqa"
        function typeQuery(value: string): void { searchField.text = value }
        function scale(value: real): void { FontConfig.setScale(value) }
        function addWindow(): void {
            NiriService.setWindows([{id: 55401, title: "unique fixture 330", app_id: "fixture", workspace_id: 1}])
        }
        function state(): string {
            const row = resultsList.itemAtIndex(0)
            const content = row?.children.find(c => c instanceof RowLayout)
            return JSON.stringify({shown: launcher.visible, search: searchField.activeFocus, n: resultsList.count,
                info: row?.modelData.type === "info", pressable: row?.children.find(c => c instanceof MouseArea)?.enabled,
                fit: row && content && row.height >= content.implicitHeight,
                empty: emptyResults.visible && emptyResults.width > 0 && emptyResults.height > 0,
                message: emptyResults.Accessible.name, kind: emptyResults.kind, mode: launcher.mode, current: resultsList.currentIndex,
                scale: FontConfig.scale})
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and Quickshell")
class KeyboardUsabilityTests(unittest.TestCase):
    def setUp(self):
        self.fixture = display.BarEdgesTests("runTest")
        self.addCleanup(self.fixture.doCleanups)
        self.fixture.setUp()
        self.fixture.use_fixture_stream()
        config = Path(self.fixture.shell).parent
        display.inject(config / "controlcenter/CCWidgetsPage.qml", "    id: pageWidgets\n",
                       "    function qaClockRow() { return clockSize.actions[0].parent }\n")
        self.wtype = shutil.which("wtype") if os.getenv("FENESTRA_TEST_LAUNCHER_KEYS") == "1" else None
        if self.wtype:
            # With WLR_LIBINPUT_NO_DEVICES, an idle virtual keyboard keeps
            # keyboard focus mapped between short-lived wtype commands.
            seat = subprocess.Popen([self.wtype, "-s", "60000"], env=self.fixture.env,
                                    stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
            def stop_seat():
                seat.terminate()
                seat.communicate(timeout=3)
            self.addCleanup(stop_seat)
            if shutil.which("swaymsg") and self.fixture.env.get("SWAYSOCK"):
                def keyboard_attached():
                    proc = subprocess.run(["swaymsg", "-r", "-t", "get_inputs"], env=self.fixture.env,
                                          text=True, capture_output=True, check=True, timeout=3)
                    return any(i["type"] == "keyboard" for i in json.loads(proc.stdout))
                display.until(keyboard_attached, bool, "virtual seat has a keyboard")
        if not self.wtype:
            shell = config / "shell.qml"
            display.inject(shell, "import QtQuick\n", "import QtTest\nimport QtQuick.Controls\n")
            display.inject(shell, "    id: rootShell\n", INPUT)
        for file, root, hook in (("ControlCenter.qml", "root", CENTER), ("AppLauncher.qml", "launcher", LAUNCHER)):
            path = config / file
            display.inject(path, f"    id: {root}\n", hook)

    def key(self, name):
        if self.wtype:
            key = {"escape": "Escape", "down": "Down", "right": "Right", "enter": "Return"}[name]
            # wtype registers a fresh virtual keyboard each time. Let the
            # compositor attach it to the seat before pressing the key, then
            # dispatch the release before the temporary keyboard disappears.
            subprocess.run([self.wtype, "-s", "150", "-k", key, "-s", "100"],
                           env=self.fixture.env, check=True, capture_output=True, timeout=5)
        else:
            self.assertEqual(self.fixture.call("key", name, target="qaInput"), "true")

    def state(self, target):
        return json.loads(self.fixture.call("state", target=target))

    def test_escape_from_empty_search_restores_navigation(self):
        shell = self.fixture
        with shell.shell_session():
            shell.call("open", "widgets", target="controlcenter")
            shell.call("search", "no-such-setting", target="controlcenter")
            read = lambda: self.state("keyqa")
            display.until(read, lambda s: s["search"] and s["query"] == "no-such-setting", "search ready")
            self.key("escape")
            display.until(read, lambda s: s["search"] and not s["query"], "first Escape clears the query")
            self.key("escape")
            display.until(read, lambda s: s["navigation"] and s["shown"], "empty search gives focus back")
            self.key("down")
            display.until(read, lambda s: s["page"] != "widgets", "arrow changes the page again")
            self.key("escape")
            display.until(read, lambda s: not s["shown"], "Escape closes center")

    def test_widget_slider_focus_and_notification_actions(self):
        shell = self.fixture
        with shell.shell_session():
            shell.call("open", "widgets", target="controlcenter")
            widget = lambda: json.loads(shell.call("widgetState", target="keyqa"))
            display.until(widget, lambda s: s["ready"] and s["keepsFocus"], "slider leaves navigation in control")
            self.key("enter")
            # Switch rows and spacing choices reflow at large text or a narrow width.
            for _ in range(12):
                if widget()["focused"] == "widget-clock-size-decrease":
                    break
                self.key("down")
            self.assertEqual(widget()["focused"], "widget-clock-size-decrease")
            self.key("right")
            display.until(widget, lambda s: s["focused"] == "widget-clock-size-increase",
                          "keyboard reaches clock size increase")
            self.key("enter")
            display.until(widget, lambda s: s["scale"] == 1.05, "keyboard adjustment applied")
            if not self.wtype:  # local QtTest can exercise the pointer too
                self.assertEqual(shell.call("clickClockSlider", target="qaInput"), "true")
                display.until(widget, lambda s: s["scale"] != 1.05, "pointer click adjusted clock scale")
            self.key("escape")
            display.until(lambda: self.state("keyqa"), lambda s: not s["shown"], "Escape after using widget controls")
            shell.call("open", "notifications", target="controlcenter")
            shell.call("notificationFixture", target="keyqa")
            counts = lambda: json.loads(shell.call("noticeCounts", target="keyqa"))
            display.until(counts, lambda n: n[:2] == [2, 1], "both target notices and an unrelated group exist")
            display.until(lambda: shell.call("clearExample", target="keyqa"), lambda s: s == "true", "named clear action")
            display.until(counts, lambda n: n == [0, 1, 0], "only target history and banners were cleared")

    def test_launcher_inert_help_and_large_text(self):
        shell = self.fixture
        with shell.shell_session():
            shell.call("toggle", target="launcher")
            read = lambda: self.state("launcherqa")
            display.until(read, lambda s: s["search"], "launcher ready")
            shell.call("typeQuery", "@", target="launcherqa")  # fixture stubs cliphist with /bin/false
            display.until(read, lambda s: s["empty"] and s["kind"] == "error", "backend failure is not an empty clipboard")
            shell.call("typeQuery", "#no-such-window", target="launcherqa")
            display.until(read, lambda s: s["empty"] and s["n"] == 0 and bool(s["message"]), "empty list explains itself")
            self.key("enter")
            self.assertTrue(read()["shown"])
            shell.call("typeQuery", "#unique fixture 330", target="launcherqa")
            shell.call("addWindow", target="launcherqa")
            display.until(read, lambda s: s["n"] == 1 and s["current"] == 0, "first arriving match is selected")
            shell.call("typeQuery", ">", target="launcherqa")
            shell.call("scale", "1.5", target="launcherqa")
            display.until(read, lambda s: s["scale"] == 1.5 and s["n"] > 0 and s["fit"] and s["pressable"], "150% result labels fit")
            shell.call("typeQuery", "> no-such-action", target="launcherqa")
            display.until(read, lambda s: s["info"] and s["pressable"] is False, "explanation is not a button")
            self.key("enter")
            self.assertTrue(read()["shown"])


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
