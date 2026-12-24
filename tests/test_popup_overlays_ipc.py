"""Private, synthetic-only integration checks for the popup polish.
Never dispatch clipboard, session, or power operations to the login session.
"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import time
import unittest

import test_bar_edges_ipc as display


CLIP = """
    IpcHandler {
        target: "clipViewQA"
        function state(): string {
            const pt = emptyMessage.mapToItem(itemsList, 0, 0)
            const item = rep.itemAt(root.selected), pos = item?.mapToItem(sheet, 0, 0)
            return JSON.stringify({shown: root.visible, ready: !listProc.running,
                search: searchField.activeFocus, pending: root.pending, rows: root.filteredItems.length,
                failed: root.failed, message: emptyMessage.title, empty: emptyMessage.visible,
                rect: [pt.x, pt.y, emptyMessage.width, emptyMessage.height],
                view: [0, 0, itemsList.width, itemsList.height],
                index: root.selected, tile: pos ? [pos.x,pos.y,item.width,item.height] : [],
                frame:[0,0,sheet.width,sheet.height], short:sheet.shortForm, outerScroll:sheet.contentY})
        }
        function last(): void { root.selectItem(root.filteredItems.length - 1) }
        function query(q: string): void { searchField.text = q }
        function confirmHidden(): void { root.copyItem(root.filteredItems[0], false) }
        function back(): void { root.goBack() }
        function reopen(): void { root.dismiss(); root.togglePanel() }
    }
"""

POWER = """
    property int qaCalls: 0
    property var qaEvent: null
    IpcHandler {
        target: "powerViewQA"
        function focusTile(index: int): bool {
            const tile = rep.itemAt(index)
            if (!tile || !tile.enabled) return false
            tile.forceActiveFocus(Qt.TabFocusReason)
            return tile.activeFocus
        }
        function key(pressed: bool): bool {
            try {
                if (!root.qaEvent) root.qaEvent = Qt.createQmlObject("import QtTest; TestEvent {}", panel)
                return pressed ? root.qaEvent.keyPress(Qt.Key_Space, Qt.NoModifier, 0)
                               : root.qaEvent.keyRelease(Qt.Key_Space, Qt.NoModifier, 0)
            } catch (_) { return false }
        }
        function hide(): void { root.dismiss() }
        function state(): string {
            const tile = rep.itemAt(4), p = tile?.mapToItem(scroll, 0, 0)
            return JSON.stringify({shown: root.visible, focus: !!tile?.activeFocus,
                ready: root.revealProgress === 1 && !!tile, called: root.qaCalls,
                label: tile?.Accessible.name || "", hint: tile?.Accessible.description || "",
                rect: p ? [p.x, p.y, tile.width, tile.height] : [],
                view:[0,0,scroll.width,scroll.height]})
        }
    }
"""

THEME = """
    IpcHandler {
        target: "themeViewQA"
        function reopen(): void { menuBox.focusIndex = 0; root.dismiss(); root.togglePanel() }
        function state(): string {
            return JSON.stringify({shown: root.visible, ready: root.revealProgress === 1,
                index: menuBox.focusIndex, expected: menuBox.choices.findIndex(c => c.key === Theme.uiStyle),
                fit: menuBox.y >= 0 && menuBox.y + menuBox.height <= root.height + 1})
        }
    }
"""

NOTICE = """
    IpcHandler {
        target: "noticeViewQA"
        function seed(): void {
            NotificationService.popups = Array.from({length:5}, (_,i) => ({
                id:i+1, appName:"Popup fixture", count:1, summary:"Banners on a small screen",
                body:"Synthetic notifications, isolated from the login session.",
                actions:[{identifier:"a",text:"Action"},{identifier:"b",text:"Secondary"}],
                urgency:1, expiresAt:0, preview:i===0, image:"file:///missing-popup-fixture.png"
            }))
        }
        function bottom(): void { viewport.contentY = Math.max(0, viewport.contentHeight - viewport.height) }
        function redact(): void {
            NotificationService.focusRules = [{kind:"monitor", value: root.screen.name, action:"private", enabled:true}]
        }
        function state(): string {
            const card = popupColumn.children[0]
            return JSON.stringify({shown: root.visible, focus: root.WlrLayershell.keyboardFocus === WlrKeyboardFocus.None,
                full: viewport.contentHeight, h: viewport.height, offset: viewport.contentY,
                w: root.width, screen: root.screen?.width ?? 0, hiddenPreview: card?.qaImageGone ?? false, redacted:card?.redacted ?? false, imageSource:card?.qaImageSource || ""})
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class PopupOverlayTests(unittest.TestCase):
    def setUp(self):
        sh = display.BarEdgesTests("runTest")
        self.addCleanup(sh.doCleanups)
        sh.setUp()
        # For a real isolated Hyprland run use its native adapter; the usual
        # Niri fixture supplies deterministic workspace state elsewhere.
        if not (os.environ.get("FENESTRA_POPUP_QA_NATIVE_HYPR") == "1"
                and sh.env.get("HYPRLAND_INSTANCE_SIGNATURE")):
            sh.use_fixture_stream()
        self.sh = sh
        src = Path(sh.shell).parent
        # The real view and controls stay untouched; replace the two side
        # effect boundaries in this private client, so even a test failure
        # cannot execute a power command or read/copy clipboard data.
        power = src / "PowerMenu.qml"
        raw = power.read_text()
        self.assertEqual(raw.count("Quickshell.execDetached(cmd)"), 1)
        power.write_text(raw.replace("Quickshell.execDetached(cmd)", "root.qaCalls++"))
        (src / "tools/clipboard.py").write_text(
            "import os\nfrom pathlib import Path\nprint(Path(os.environ['CLIP_FIXTURE']).read_text())\n")
        stubs = Path(sh.env["HOME"]) / "bin"
        for name in ("wl-copy", "wl-paste", "systemctl", "loginctl", "pkexec", "hyprlock", "swaylock"):
            (stubs / name).symlink_to("/bin/false")
        self.data = Path(sh.env["HOME"]) / "synthetic-clipboard"
        sh.env["CLIP_FIXTURE"] = str(self.data)
        self.data.write_text("null")
        if os.getenv("FENESTRA_POPUP_QA_ARTIFACTS"):
            shell = Path(sh.shell)
            shell.write_text(shell.read_text().replace("precision: SystemClock.Seconds", "precision: SystemClock.Minutes", 1))
            (src / "widget-config.json").write_text(json.dumps(dict(
                json.loads((src / "widget-config.default.json").read_text()), clockShowSeconds=False)))
        display.inject(src / "ClipboardMenu.qml", "    id: root\n", CLIP)
        display.inject(power, "    id: root\n", POWER)
        display.inject(src / "ThemeMenu.qml", "    id: root\n", THEME)
        notif = src / "NotificationPopup.qml"
        notif.write_text(notif.read_text().replace("import QtQuick\n", "import QtQuick\nimport Quickshell.Io\n", 1))
        display.inject(notif, "    id: root\n", NOTICE)
        display.inject(notif, "                    id: notifCard\n",
                       "                    readonly property bool qaImageGone: previewImage.status === Image.Error && !previewImage.parent.visible\n                    readonly property string qaImageSource: previewImage.source.toString()\n")

    def state(self, view):
        return json.loads(self.sh.call("state", target=view + "ViewQA"))

    def await_state(self, view, matches):
        return display.until(lambda: self.state(view), matches, view)

    def toggle(self, name):
        self.sh.call("toggle", target=name)

    def capture(self, name):
        folder = os.environ.get("FENESTRA_POPUP_QA_ARTIFACTS")
        if folder and Path(folder).is_dir() and shutil.which("grim"):
            # A property change precedes the compositor's newly presented frame.
            time.sleep(0.18)
            subprocess.run(["grim", str(Path(folder) / (name + ".png"))],
                           env=self.sh.env, check=True, capture_output=True, timeout=5)

    def test_errors_search_confirmation_and_reopen(self):
        with self.sh.shell_session():
            self.sh.call("configure", "top", "1.5")
            self.toggle("clipboard")
            err = self.await_state("clip", lambda s: s["failed"] and s["ready"] and s["search"] and s["empty"])
            self.assertTrue(display.within(err["rect"], err["view"]), err)
            self.capture("clipboard-unavailable")
            # A second open reads fresh state; no hidden row contents, even in test data.
            self.data.write_text(json.dumps([{"id":"7","hidden":True,"text":"","kind":"text","pinned":False}]))
            self.sh.call("reopen", target="clipViewQA")
            self.await_state("clip", lambda s: not s["failed"] and s["rows"] == 1 and s["search"])
            self.sh.call("confirmHidden", target="clipViewQA")
            self.assertEqual(self.state("clip")["pending"], "copyHidden")
            self.sh.call("back", target="clipViewQA")
            self.assertEqual(self.state("clip")["pending"], "")
            self.sh.call("query", "missing", target="clipViewQA")
            empty = self.await_state("clip", lambda s: s["empty"] and not s["failed"])
            self.assertTrue(display.within(empty["rect"], empty["view"]), empty)
            self.data.write_text("[]")
            self.sh.call("reopen", target="clipViewQA")
            clean = self.await_state("clip", lambda s: s["ready"] and s["empty"] and s["search"])
            self.assertNotEqual(clean["message"], err["message"])
            self.assertNotEqual(clean["message"], empty["message"])
            self.data.write_text(json.dumps([{"id":str(i),"text":f"Example {i}","kind":"text","pinned":False}
                                            for i in range(24)]))
            self.sh.call("reopen", target="clipViewQA")
            self.await_state("clip", lambda s: s["ready"] and s["rows"] == 24 and len(s["tile"]) == 4)
            self.sh.call("last", target="clipViewQA")
            last = self.await_state("clip", lambda s: s["index"] == 23 and display.within(s["tile"], s["frame"]))
            if last["short"]:
                self.assertGreater(last["outerScroll"], 0)


    def test_passive_banners_scroll_and_theme_reopen(self):
        with self.sh.shell_session():
            self.sh.call("configure", "right", "1.5")
            self.sh.call("seed", target="noticeViewQA")
            notice = self.await_state("notice", lambda s: s["shown"] and s["full"] > s["h"] and s["hiddenPreview"])
            self.assertTrue(notice["focus"])
            self.assertLessEqual(notice["w"], notice["screen"])
            self.sh.call("bottom", target="noticeViewQA")
            self.assertGreater(self.state("notice")["offset"], 0)
            self.capture("scrollable-banners")
            self.sh.call("redact", target="noticeViewQA")
            self.await_state("notice", lambda s: s["redacted"] and not s["imageSource"])
            self.sh.call("set", "material", target="style")
            self.toggle("thememenu")
            self.await_state("theme", lambda s: s["ready"] and s["fit"] and s["expected"] == 1)
            self.sh.call("reopen", target="themeViewQA")
            self.await_state("theme", lambda s: s["ready"] and s["index"] == s["expected"] == 1)

    def test_power_short_press_and_interrupted_hold_are_safe(self):
        with self.sh.shell_session():
            self.sh.call("configure", "top", "1.5")
            self.toggle("powermenu")
            self.await_state("power", lambda s: s["ready"])
            self.assertEqual(self.sh.call("focusTile", "4", target="powerViewQA"), "true")
            p = self.await_state("power", lambda s: s["focus"] and display.within(s["rect"], s["view"]))
            self.assertTrue(p["hint"] and p["label"])
            self.capture("power-actions")
            if self.sh.call("key", "true", target="powerViewQA") != "true":
                self.skipTest("QtTest input module unavailable")
            self.sh.call("key", "false", target="powerViewQA")
            self.assertEqual(self.state("power")["called"], 0)
            self.sh.call("key", "true", target="powerViewQA")
            self.sh.call("hide", target="powerViewQA")
            self.sh.call("key", "false", target="powerViewQA")
            self.await_state("power", lambda s: not s["shown"])
            self.toggle("powermenu")
            self.await_state("power", lambda s: s["ready"])
            self.assertEqual(self.sh.call("focusTile", "4", target="powerViewQA"), "true")
            self.sh.call("key", "true", target="powerViewQA")
            self.await_state("power", lambda s: not s["shown"] and s["called"] == 1)
            self.sh.call("key", "false", target="powerViewQA")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
