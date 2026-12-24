"""Use the real extension manager, Widgets page and passive Wayland panel in a private session."""
import json
import os
from pathlib import Path
import struct
import unittest

import test_bar_edges_ipc as display

ROOT = Path(__file__).resolve().parents[1]
HOOK = """
    IpcHandler {
        target: "extwidgetqa"
        function activate(id: string): bool {
            if (controlCenter.currentPage !== "extensions") return false
            const nav = controlCenter.activePage?.gridNavigation
            for (let i=1;i<(nav?.count || 0);i++) {
                const card = nav.itemAt(i)
                if (card && card.modelData.id === id) return card.activate() === true
            }
            return false
        }
        function rescan(): bool { return ExtensionService.refresh() }
        function find(root, name) {
            if (!root || root.objectName === name) return root
            for (const child of (root.children || [])) {
                const found = find(child, name); if (found) return found
            }
            return null
        }
        function summary(item) {
            if (!item) return []
            const out = []
            for (let i=0; i<item.count; ++i) {
                const c = item.itemAt(i)
                if (c) out.push([c.widget.id,c.widget.kind,c.valueText,c.width,c.height,c.visible,c.iconGlyph])
            }
            return out
        }
        function capture(): bool {
            const panel = ExtensionService.qaPanel
            const card = find(panel?.contentItem, "extension-desktop-left")?.itemAt(0)
            return card ? card.grabToImage(res => res.saveToFile(Quickshell.env("FENESTRA_TEST_WIDGET_PNG"))) : false
        }
        function state(): string {
            const p = ExtensionService.qaPanel
            const left = find(p?.contentItem, "extension-desktop-left")
            const right = find(p?.contentItem, "extension-desktop-right")
            const managerEntry = ExtensionService.entries.find(e => e.id === "reading.shelf")
            const center = find(controlCenter.activePage, "extension-widget-catalog")
            return JSON.stringify({ startup: !!p, loaded:ExtensionService.loaded, busy:ExtensionService.busy,
                shown: p?.visible || false, error: ExtensionService.error, widgets:ExtensionService.widgets.length,
                current: controlCenter.currentPage, left:summary(left), right:summary(right), center:summary(center),
                mode:managerEntry ? managerEntry.enabled ? "on" : managerEntry.changed ? "changed" : "off" : "missing",
                geom: [p?.width,p?.height,left?.x,left?.width,right?.x,right?.width] })
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class ExtensionWidgetTests(unittest.TestCase):
    def test_enable_render_revoke_reapprove_restart_and_remove(self):
        suite = display.BarEdgesTests("runTest")
        self.addCleanup(suite.doCleanups)
        suite.setUp()
        config = Path(suite.shell).parent
        home = Path(suite.env["HOME"])
        suite.env["FENESTRA_NO_EXTENSIONS"] = "0"
        img = home / "card.png"
        suite.env["FENESTRA_TEST_WIDGET_PNG"] = str(img)
        local = Path(suite.env["XDG_CONFIG_HOME"]) / "fenestra/extensions/reading.shelf.json"
        local.parent.mkdir(parents=True)
        source = (ROOT / "docs/examples" / local.name).read_text()
        local.write_text(source)
        # Observe the real integrated surface, not a second panel instantiated by this test.
        display.inject(config / "ExtensionService.qml", "    id: root\n", "    property var qaPanel: null\n")
        display.inject(config / "ExtensionWidgetPanel.qml", "    id: panel\n",
                       '    Component.onDestruction: if (ExtensionService.qaPanel === panel) ExtensionService.qaPanel = null\n')
        p = config / "ExtensionWidgetPanel.qml"
        s = p.read_text()
        p.write_text(s.replace("Component.onCompleted: ExtensionService.ensureLoaded()",
                               "Component.onCompleted: { ExtensionService.qaPanel=panel; ExtensionService.ensureLoaded() }"))
        display.inject(Path(suite.shell), "    id: rootShell\n", HOOK)
        def call(*args):
            return suite.call(*args, target="extwidgetqa")
        def wait(predicate, label):
            return display.until(lambda: json.loads(call("state")), predicate, label, timeout=9)
        def open_page(page):
            suite.call("open", page, target="controlcenter")
            display.until(lambda: suite.call("pageReady", page), lambda s: s == "true", page + " ready")
        def toggle():
            # Opening the manager can trigger a real asynchronous manifest re-scan.
            # A disabled button must not report a successful grant/revoke action.
            display.until(lambda: call("activate", "reading.shelf"), lambda s: s == "true",
                          "enabled extension control accepted the action", timeout=9)
        def rescan():
            display.until(lambda: call("rescan"), lambda s: s == "true", "manifest rescan accepted", timeout=9)
        def rendered(s):
            return (s["shown"] and s["widgets"] == 5 and len(s["left"]) == len(s["right"]) == 1
                    and min(s["left"][0][3:5] + s["right"][0][3:5]) > 0 and s["right"][0][2].endswith("%"))
        with suite.shell_session():
            wait(lambda s: s["startup"] and s["loaded"] and s["mode"] == "off" and not s["shown"], "off by default")
            open_page("extensions")
            toggle()
            s = wait(rendered, "desktop card delegates laid out with live system values")
            self.assertRegex(s["left"][0][2], r"^\d\d:\d\d$")
            self.assertEqual([s["left"][0][0], s["right"][0][0]], ["reading.shelf/time", "reading.shelf/ram"])
            width, height, lx, lw, rx, rw = s["geom"]
            self.assertTrue(0 <= lx < lx+lw <= rx < rx+rw <= width and height > 0, s)
            self.assertEqual(call("capture"), "true")
            display.until(lambda: img.stat().st_size if img.exists() else 0, lambda n: n > 200, "rendered card PNG")
            png = img.read_bytes()
            self.assertEqual(png[:8], b"\x89PNG\r\n\x1a\n")
            self.assertEqual(struct.unpack(">II", png[16:24]), (int(s["left"][0][3]), int(s["left"][0][4])))
            open_page("widgets")
            cells = wait(lambda s: len(s["center"]) == 5, "real Widgets page")["center"]
            self.assertEqual([c[1] for c in cells], ["value","progress","text","status","icon"])
            self.assertIn("Remember the page", cells[2][2])
            self.assertTrue(cells[4][6])
            open_page("extensions")
            toggle()
            wait(lambda s: s["mode"] == "off" and not s["shown"] and not s["widgets"], "manager revoke")
            toggle()
            wait(rendered, "re-enable")
            local.write_text(source + "\n")  # Changed bytes invalidate the exact reviewed manifest.
            rescan()
            wait(lambda s: s["mode"] == "changed" and not s["shown"] and not s["widgets"], "stale digest revokes")
            toggle()
            wait(rendered, "re-approve after review")
        with suite.shell_session():
            wait(rendered, "approved desktop widgets restore on startup without opening settings")
            local.unlink()
            rescan()
            wait(lambda s: s["mode"] == "missing" and not s["widgets"] and not s["shown"], "file removal")
        log = suite.log.read_text()
        self.assertNotRegex(log, r"ExtensionWidget(?:Panel|Card|Shelf)\.qml:\d+:\d+: (TypeError|ReferenceError)")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
