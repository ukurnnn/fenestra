"""Input, anchored geometry and reversible close on the real shell in an isolated session."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import unittest

import test_bar_edges_ipc as display


HOOK = """
    property var qaEvent: null
    property string qaAction: ""
    property var qaObservation: []
    function qaNetworkButton() {
        return BarConfig.vertical ? sideRailLoader.item?.itemFor("network") : netIsland
    }
    function qaCard(win) { return win.contentItem.children.find(c => c instanceof BarPopupSurface) }
    function qaDescendant(item, matches) {
        if (matches(item)) return item
        for (const child of item.children ?? []) {
            const found = qaDescendant(child, matches)
            if (found) return found
        }
        return null
    }
    function qaFrame(win) {
        const c = qaCard(win)
        return [c.x, c.y, c.width, c.height]
    }
    function qaInterrupt() {
        const p = calendarPopup.revealProgress
        if (!qaAction || !calendarPopup.closing || p <= 0 || p >= 1) return
        const rect = qaFrame(calendarPopup), op = qaAction
        qaAction = ""
        if (op === "reverse") calendarPopup.togglePanel()
        else Theme.sheenEnabled = false
        qaObservation = [p, calendarPopup.revealProgress, rect, qaFrame(calendarPopup)]
    }
    Connections {
        target: calendarPopup
        function onRevealProgressChanged() { if (rootShell.qaAction) Qt.callLater(rootShell.qaInterrupt) }
    }
    IpcHandler {
        target: "popupinputqa"
        function input(): bool {
            try { rootShell.qaEvent = Qt.createQmlObject('import QtTest; TestEvent {}', rootShell) } catch (e) {}
            return !!rootShell.qaEvent
        }
        function configure(edge: string): void {
            Theme.sheenEnabled = false
            BarConfig.compact = true
            BarConfig.setPosition(edge)
        }
        function relocate(section: string): void { BarConfig.moveModuleToSection("network", section) }
        function clickBar(): bool {
            const button = rootShell.qaNetworkButton()
            if (!button || !button.visible || button.width < 1 || button.height < 1) return false
            const pt = button.mapToItem(mainPanel.contentItem, button.width / 2, button.height / 2)
            return rootShell.qaEvent.mouseClick(mainPanel.contentItem, pt.x, pt.y, Qt.LeftButton, Qt.NoModifier, 0)
        }
        function sample(): string {
            const win = networkPopup, card = rootShell.qaCard(win), b = rootShell.qaNetworkButton()
            const pt = b ? b.mapToItem(mainPanel.contentItem, b.width / 2, b.height / 2) : Qt.point(-1, -1)
            return JSON.stringify({open: win.visible, edge: win.barEdge, panel: [mainPanel.width,mainPanel.height],
                output:[win.screen?.width, win.screen?.height], button:[pt.x,pt.y], rect: rootShell.qaFrame(win),
                inset: win.barInset, reveal: win.revealProgress, trigger: !!win.triggerItem?.visible})
        }
        function focusControl(): bool {
            const control = rootShell.qaDescendant(rootShell.qaCard(networkPopup), c => c instanceof Flickable)
            if (!control) return false
            control.forceActiveFocus(Qt.TabFocusReason)
            return control.activeFocus
        }
        function key(): bool { return rootShell.qaEvent.keyClick(Qt.Key_Escape, Qt.NoModifier, 0) }
        function clickOutside(second: bool): bool {
            const win = networkPopup
            return rootShell.qaEvent.mouseClick(win.contentItem,1,1,second ? Qt.RightButton : Qt.LeftButton,Qt.NoModifier,0)
        }
        function openMonitor(): void { sysPopup.toggleFromBar() }
        function mapped(name: string): string {
            const w = ({weather:weatherPopup, audiopopup:audioPopup, networkpopup:networkPopup,
                        powermenu:powerMenu, sysmon:sysPopup.item, clipboard:clipboardMenu})[name]
            return JSON.stringify([!!w?.visible, !!w?.contentItem.Window.window?.active])
        }
        function clipboardText(): string { return clipboardMenu.searchText }
        function motion(on: bool): void { Theme.sheenEnabled = on }
        function interrupt(op: string): void { rootShell.qaAction = op; rootShell.qaObservation = []; calendarPopup.dismiss() }
        function transition(): string {
            return JSON.stringify([calendarPopup.visible, calendarPopup.closing, calendarPopup.revealProgress, rootShell.qaObservation])
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class PopupInputTests(unittest.TestCase):
    def setUp(self):
        fixture = self.shell = display.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        fixture.use_fixture_stream()
        display.inject(Path(fixture.shell), "    id: rootShell\n", HOOK)
        self.wtype = shutil.which("wtype") if os.getenv("FENESTRA_TEST_LAUNCHER_KEYS") == "1" else None

    def qa(self, *args):
        return self.shell.call(*args, target="popupinputqa")

    def state(self):
        return json.loads(self.qa("sample"))

    def test_compact_trigger_four_edges_and_outside_click(self):
        with self.shell.shell_session():
            if self.qa("input") != "true":
                self.skipTest("QtTest required for simulated real pointer input")
            for edge in display.EDGES:
                with self.subTest(edge=edge):
                    self.qa("configure", edge)
                    vert = edge in ("left", "right")
                    display.until(self.shell.state, lambda s: s["edge"] == edge and s["rail"] == vert
                                  and (s["panel"][0] == 68 if vert else s["panel"][1] == 52), "bar configured")
                    self.assertEqual(self.qa("clickBar"), "true")
                    s = display.until(self.state, lambda d: d["open"] and d["reveal"] == 1
                                      and d["edge"] == edge and min(d["rect"][2:]) > 50, "actual bar click")
                    x, y, w, h = s["rect"]; sw, sh = s["output"]; bx, by = s["button"]
                    self.assertTrue(s["trigger"], "compact popup must anchor to the visible module")
                    self.assertTrue(display.within(s["rect"], [0, 0, sw, sh]))
                    if vert:
                        self.assertAlmostEqual(y, max(8, min(sh-h-8, by-h/2)), delta=1)
                        self.assertEqual(x if edge == "left" else sw-w-x, s["inset"]+8)
                    else:
                        self.assertAlmostEqual(x, max(8, min(sw-w-8, bx-w/2)), delta=1)
                        self.assertEqual(y if edge == "top" else sh-h-y, s["inset"]+8)
                    self.assertEqual(self.qa("clickOutside", str(edge in ("bottom", "right")).lower()), "true")
                    display.until(self.state, lambda d: not d["open"], "click outside restores underlying surface")

    def test_open_popup_follows_live_reorder_and_releases_on_edge_change(self):
        def anchored(s, vertical):
            x, y, w, h = s["rect"]; sw, sh = s["output"]; bx, by = s["button"]
            wanted = max(8, min(sh-h-8, by-h/2)) if vertical else max(8, min(sw-w-8, bx-w/2))
            return s["open"] and s["trigger"] and s["reveal"] == 1 and abs((y if vertical else x)-wanted) <= 1

        with self.shell.shell_session():
            for edge, next_edge in (("top", "left"), ("left", "bottom")):
                vert = edge == "left"
                self.qa("configure", edge)
                self.qa("relocate", "right")
                display.until(self.shell.state, lambda s: s["edge"] == edge and s["rail"] == vert, "module group mapped")
                self.shell.call("toggle", target="networkpopup")
                before = display.until(self.state, lambda s: anchored(s, vert), "first anchor")["button"]
                self.qa("relocate", "left")
                axis = 1 if vert else 0
                display.until(self.state, lambda s: anchored(s, vert) and abs(s["button"][axis]-before[axis]) > 50,
                              "open popup follows the relocated module")
                self.qa("configure", next_edge)
                display.until(self.state, lambda s: not s["open"], "old edge unmapped")

    def start_keyboard(self):
        seat = subprocess.Popen([self.wtype, "-s", "60000"], env=self.shell.env,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        def stop_seat():
            seat.terminate()
            seat.wait(timeout=3)
        self.addCleanup(stop_seat)

    def send_keys(self, *args):
        subprocess.run([self.wtype, "-s", "150", *args, "-s", "100"], env=self.shell.env,
                       check=True, capture_output=True, timeout=5)

    def test_unfocused_cards_accept_native_escape_and_search_keeps_focus(self):
        if not self.wtype:
            self.skipTest("requires isolated compositor virtual keyboard")
        self.start_keyboard()
        def mapped(name):
            return json.loads(self.qa("mapped", name))
        with self.shell.shell_session():
            # No synthetic focusControl(), pointer click, or Tab between
            # mapping and Escape: this is how a newly opened card is used.
            for name in ("weather", "audiopopup", "networkpopup", "powermenu", "sysmon"):
                with self.subTest(popup=name):
                    if name == "sysmon":
                        self.qa("openMonitor")
                    else:
                        self.shell.call("toggle", target=name)
                    display.until(lambda: mapped(name), lambda s: s == [True, True], "mapped " + name)
                    self.send_keys("-k", "Escape")
                    display.until(lambda: mapped(name), lambda s: not s[0], "native Escape closes " + name)
            self.shell.call("toggle", target="clipboard")
            display.until(lambda: mapped("clipboard"), lambda s: s == [True, True], "mapped clipboard")
            self.send_keys("needle")
            display.until(lambda: self.qa("clipboardText"), lambda s: s == "needle", "initial text input retained")

    def test_escape_from_focused_descendant(self):
        if self.wtype:
            self.start_keyboard()
        with self.shell.shell_session():
            if not self.wtype and self.qa("input") != "true":
                self.skipTest("requires isolated virtual keyboard or QtTest")
            self.shell.call("toggle", target="networkpopup")
            display.until(self.state, lambda d: d["open"] and d["reveal"] == 1, "shortcut opened network")
            display.until(lambda: self.qa("focusControl"), lambda r: r == "true", "focus inside network card")
            if self.wtype:
                self.send_keys("-k", "Escape")
            else:
                self.assertEqual(self.qa("key"), "true")
            display.until(self.state, lambda d: not d["open"], "Escape bubbled from content")

    def test_layout_stays_still_when_dismiss_is_interrupted(self):
        def read():
            return json.loads(self.qa("transition"))
        with self.shell.shell_session():
            self.qa("motion", "true")
            self.shell.call("toggle", target="calendar")
            for op in ("reverse", "reduce"):
                display.until(read, lambda r: r[:3] == [True, False, 1], "settled calendar")
                self.qa("interrupt", op)
                s = display.until(read, lambda r: bool(r[3]), "intermediate close frame")
                before, after, rect1, rect2 = s[3]
                self.assertTrue(0 < before < 1)
                self.assertEqual(rect1, rect2, "reversal/reduced motion must not relayout the popup")
                if op == "reverse":
                    self.assertAlmostEqual(before, after, places=5)
                else:
                    self.assertEqual(after, 0)
                    display.until(read, lambda v: not v[0], "reduced close unmaps")
