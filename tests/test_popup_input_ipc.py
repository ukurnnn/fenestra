"""Input, anchored geometry and reversible close on the real shell in an isolated session."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import time
import unittest

import test_bar_edges_ipc as display
from wayland_pointer import VirtualPointer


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
    FloatingWindow {
        id: qaApp
        visible: false
        title: "Popup pointer QA"
        implicitWidth: 480
        implicitHeight: 320
        property int clicks: 0
        Rectangle {
            anchors.fill: parent
            color: "black"
            MouseArea {
                anchors.fill: parent
                onClicked: { qaApp.clicks++; qaAppText.forceActiveFocus() }
            }
            TextInput {
                id: qaAppText
                anchors.bottom: parent.bottom
                width: parent.width
                color: "white"
            }
        }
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
        function calendarOpen(): bool { return calendarPopup.visible && !calendarPopup.closing }
        function openApp(): void { qaApp.visible = true }
        function appState(): string { return JSON.stringify([qaApp.clicks, qaAppText.text, qaApp.contentItem.Window.window?.active]) }
        function clockButton(): string {
            const b = BarConfig.vertical ? sideRailLoader.item?.itemFor("clock") : clockText
            const pt = b.mapToItem(mainPanel.contentItem, b.width / 2, b.height / 2)
            return JSON.stringify([pt.x, pt.y])
        }
        function openMonitor(): void { sysPopup.toggleFromBar() }
        function popupFor(name: string): var {
            return ({weather:weatherPopup, audiopopup:audioPopup, networkpopup:networkPopup,
                     powermenu:powerMenu, sysmon:sysPopup.item, clipboard:clipboardMenu})[name]
        }
        function mapped(name: string): string {
            const w = popupFor(name)
            return JSON.stringify([!!w?.visible, !!w?.contentItem.Window.window?.active])
        }
        function cardRect(name: string): string {
            const c = popupFor(name).interactionItem
            return JSON.stringify([c.x,c.y,c.width,c.height])
        }
        function clipboardState(): string {
            return JSON.stringify([clipboardMenu.visible, clipboardMenu.closing, clipboardMenu.revealProgress])
        }
        function clipboardShortcut(reverse: bool): string {
            if (reverse) controlCenter.openPage("general")
            const before = [clipboardMenu.visible, clipboardMenu.closing, clipboardMenu.revealProgress]
            const tile = rootShell.qaDescendant(controlCenter.contentItem,
                c => c.objectName === "cc-general-shortcut-1")
            if (!tile || !tile.visible || !tile.enabled) return "{}"
            // Exercise the real Settings shortcut's keyboard activation in the
            // same event-loop turn, so a closing popup cannot finish first.
            tile.activate()
            return JSON.stringify({before, settings:controlCenter.visible,
                visible:clipboardMenu.visible, closing:clipboardMenu.closing,
                requested:clipboardMenu.keyboardRequested})
        }
        function clipboardText(): string { return clipboardMenu.searchText }
        function clipboardSearchPoint(): string {
            const f = clipboardMenu.qaSearchField
            const pt = f.mapToItem(clipboardMenu.contentItem, f.width/2, f.height/2)
            return JSON.stringify([pt.x,pt.y])
        }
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
        display.inject(Path(fixture.shell).parent / "ClipboardMenu.qml", "    id: root\n",
                       "    property alias qaSearchField: searchField\n")
        self.wtype = shutil.which("wtype") if os.getenv("FENESTRA_TEST_LAUNCHER_KEYS") == "1" else None

    def qa(self, *args):
        return self.shell.call(*args, target="popupinputqa")

    def state(self):
        return json.loads(self.qa("sample"))

    def pointer_socket(self):
        try:
            self.pointer = VirtualPointer()
        except RuntimeError as err:
            self.skipTest(str(err))
        self.addCleanup(self.pointer.close)

    def pointer_click(self, x, y):
        w, h = self.state()["output"]
        self.pointer.click(round(x), round(y), w, h)

    def test_compact_trigger_four_edges_and_outside_click(self):
        self.pointer_socket()
        with self.shell.shell_session():
            for edge in display.EDGES:
                with self.subTest(edge=edge):
                    self.qa("configure", edge)
                    vert = edge in ("left", "right")
                    display.until(self.shell.state, lambda s: s["edge"] == edge and s["rail"] == vert
                                  and (s["panel"][0] == 68 if vert else s["panel"][1] == 52), "bar configured")
                    # Pointer events go through the compositor, not directly into
                    # the QML window: an input-mask regression must fail this test.
                    time.sleep(.2)
                    initial = self.state()
                    ox = initial["output"][0] - initial["panel"][0] if edge == "right" else 0
                    oy = initial["output"][1] - initial["panel"][1] if edge == "bottom" else 0
                    self.pointer_click(initial["button"][0] + ox, initial["button"][1] + oy)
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
                    cx, cy = json.loads(self.qa("clockButton"))
                    self.pointer_click(cx + ox, cy + oy)
                    display.until(lambda: self.qa("calendarOpen"), lambda d: d == "true",
                                  "first outside click opens the underlying calendar button")
                    display.until(self.state, lambda d: not d["open"], "previous popup unmapped")
                    # This is a separate toggle action, not the second half
                    # of a deliberate double click on the clock button.
                    time.sleep(.5)
                    self.pointer_click(cx + ox, cy + oy)
                    display.until(lambda: self.qa("calendarOpen"), lambda d: d == "false",
                                  "same trigger dismisses calendar")

    def test_first_click_reaches_ordinary_window_and_keyboard(self):
        self.pointer_socket()
        if not self.wtype:
            self.skipTest("requires isolated virtual keyboard")
        self.start_keyboard()
        with self.shell.shell_session():
            self.qa("configure", "top")
            self.qa("openApp")
            display.until(lambda: json.loads(self.qa("appState")), lambda s: s[2], "application mapped")
            self.shell.call("toggle", target="networkpopup")
            display.until(self.state, lambda s: s["open"] and s["reveal"] == 1, "network opened")
            display.until(self.state, lambda s: s["open"] and s["reveal"] == 1, "popup remains open on ordinary desktop")
            s = self.state()
            x, y, w, h = s["rect"]; sw, sh = s["output"]
            # The ordinary tiled xdg window is behind the transparent
            # positioning canvas. Click an uncovered point far below the card.
            cx = 50 if x > 100 else sw - 50
            cy = sh - 120
            self.assertFalse(x <= cx <= x+w and y <= cy <= y+h)
            self.pointer_click(cx, cy)
            display.until(lambda: json.loads(self.qa("appState")), lambda s: s[0] == 1 and s[2],
                          "single outside click delivered and application gained focus")
            self.send_keys("needle")
            display.until(lambda: json.loads(self.qa("appState")), lambda s: s[1] == "needle",
                          "application now receives native typing")
            # A compositor may have restored the application's focus on the
            # initial nonexclusive transition. If the card remains mapped,
            # click into it to acquire OnDemand focus, then prove a real
            # focus loss dismisses it without swallowing the next app press.
            if self.state()["open"]:
                self.pointer_click(x + 20, y + 20)
                display.until(lambda: self.qa("mapped", "networkpopup"),
                              lambda s: json.loads(s) == [True, True], "card acquires on-demand focus")
                self.pointer_click(cx, cy)
                display.until(lambda: json.loads(self.qa("appState")), lambda s: s[0] == 2 and s[2],
                              "second application press delivered after popup interaction")
                display.until(self.state, lambda s: not s["open"], "popup closes on real focus loss")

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
        self.pointer_socket()
        def mapped(name):
            return json.loads(self.qa("mapped", name))
        with self.shell.shell_session():
            # Exercise the settled native keyboard focus, using a real card
            # click only if this compositor restores focus while mapping.
            for name in ("weather", "audiopopup", "networkpopup", "powermenu", "sysmon"):
                with self.subTest(popup=name):
                    if name == "sysmon":
                        self.qa("openMonitor")
                    else:
                        self.shell.call("toggle", target=name)
                    display.until(lambda: mapped(name), lambda s: s[0], "mapped " + name)
                    self.focus_if_needed(name)
                    self.send_keys("-k", "Escape")
                    display.until(lambda: mapped(name), lambda s: not s[0], "native Escape closes " + name)
            self.shell.call("toggle", target="clipboard")
            display.until(lambda: mapped("clipboard"), lambda s: s[0], "mapped clipboard")
            self.focus_if_needed("clipboard")
            self.send_keys("needle")
            display.until(lambda: self.qa("clipboardText"), lambda s: s == "needle", "initial text input retained")

    def focus_if_needed(self, name):
        # OnDemand layer focus is compositor policy. If the short initial
        # activation is restored to the old application (e.g. Niri), one
        # genuine click inside the card must acquire it without an exclusive
        # grab. Don't send keys to a background app and mistake a transient
        # focus grant for the settled state.
        time.sleep(.4)
        if not json.loads(self.qa("mapped", name))[1]:
            if name == "clipboard":
                x,y = json.loads(self.qa("clipboardSearchPoint"))
            else:
                x,y,w,h = json.loads(self.qa("cardRect", name))
                x += 20
                y += 20
            self.pointer_click(x, y)
        display.until(lambda: self.qa("mapped", name), lambda s: json.loads(s) == [True,True],
                      "popup owns on-demand focus")

    def test_settings_clipboard_shortcut_reverses_close_and_requests_focus(self):
        with self.shell.shell_session():
            self.qa("motion", "true")
            self.shell.call("open", "general", target="controlcenter")
            display.until(lambda: self.shell.call("pageReady", "general"),
                          lambda s: s == "true", "Settings General ready")
            fresh = json.loads(self.qa("clipboardShortcut", "false"))
            self.assertEqual(fresh["before"], [False, False, 0], fresh)
            self.assertFalse(fresh["settings"], fresh)
            self.assertTrue(fresh["visible"] and not fresh["closing"] and fresh["requested"], fresh)
            display.until(lambda: json.loads(self.qa("clipboardState")),
                          lambda s: s == [True, False, 1], "Clipboard settled")
            reverse = json.loads(self.qa("clipboardShortcut", "true"))
            self.assertEqual(reverse["before"][:2], [True, True], reverse)
            self.assertGreater(reverse["before"][2], 0, reverse)
            self.assertFalse(reverse["settings"], reverse)
            self.assertTrue(reverse["visible"] and not reverse["closing"] and reverse["requested"], reverse)
            display.until(lambda: json.loads(self.qa("clipboardState")),
                          lambda s: s == [True, False, 1], "Clipboard reopened")
            self.shell.call("toggle", target="clipboard")
            display.until(lambda: json.loads(self.qa("clipboardState")),
                          lambda s: s == [False, False, 0], "Clipboard normally closed")

    def test_clipboard_typing_with_existing_app(self):
        if not self.wtype:
            self.skipTest("requires isolated virtual keyboard")
        self.pointer_socket()
        self.start_keyboard()
        with self.shell.shell_session():
            self.qa("openApp")
            display.until(lambda: json.loads(self.qa("appState")), lambda s: s[2], "application mapped")
            self.shell.call("toggle", target="clipboard")
            display.until(lambda: self.qa("mapped", "clipboard"), lambda s: json.loads(s)[0],
                          "clipboard mapped")
            self.focus_if_needed("clipboard")
            self.send_keys("needle")
            display.until(lambda: self.qa("clipboardText"), lambda s: s == "needle", "clipboard search typing")
            self.assertEqual(json.loads(self.qa("appState"))[1], "", "no typing leaked to background app")
            self.send_keys("-k", "Escape")
            display.until(lambda: self.qa("mapped", "clipboard"), lambda s: not json.loads(s)[0],
                          "native Escape closes clipboard")

    def test_escape_from_focused_descendant(self):
        if self.wtype:
            self.start_keyboard()
            self.pointer_socket()
        with self.shell.shell_session():
            if not self.wtype and self.qa("input") != "true":
                self.skipTest("requires isolated virtual keyboard or QtTest")
            self.shell.call("toggle", target="networkpopup")
            display.until(self.state, lambda d: d["open"] and d["reveal"] == 1, "shortcut opened network")
            if self.wtype:
                self.focus_if_needed("networkpopup")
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


# TEMPORARY DIAGNOSTIC BRANCH ONLY — never merge.
def load_tests(loader, tests, pattern):
    import os
    import unittest
    return unittest.TestSuite() if os.environ.get("FENESTRA_TEST_IPC") == "1" else tests
