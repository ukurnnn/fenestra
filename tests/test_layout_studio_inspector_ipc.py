"""Use the actual Layout Studio page/marker hit targets in an isolated shell."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display


# The test accesses controls by purpose, not by their current grid indices:
# column counts, labels and control order are presentation details.
PAGE_PROBE = """
    function qaTile(group, id) {
        const grid = {tab: tabs, corner: corners, section: sections, mod: modules,
                      move: destinations, order: moduleActions}[group]
        if (!grid) return null
        for (let i=0; i<grid.count; i++) {
            const item = grid.itemAt(i)
            if (item?.modelData.id === id && item.enabled) return item
        }
        return null
    }
    function qaMarker(part) {
        function find(item) {
            if (item.part === part) return item
            for (const child of item.children ?? []) {
                const match = find(child)
                if (match) return match
            }
            return null
        }
        return find(monitor)
    }
    function qaRatio() { return monitor.ratio }
    function qaGridBounds() {
        const r = monitor.gridBounds
        return [r.x, r.y, r.width, r.height]
    }
"""
SHELL_PROBE = """
    property var studioMouse: null
    IpcHandler {
        target: "testlayoutinspector"
        function prepare(): bool {
            WidgetConfig.setClocksEnabled(true)
            WidgetConfig.setStatsEnabled(true)
            WidgetConfig.setStatsPosition("top-left")
            WidgetConfig.setClockPosition("top-right")
            controlCenter.openFrom(null, "layoutstudio")
            rootShell.studioMouse = Qt.createQmlObject("import QtTest; TestEvent {}", rootShell)
            return !!rootShell.studioMouse
        }
        function scale(s: real): void { FontConfig.setScale(s) }
        function clickMarker(part: string): bool {
            const p = controlCenter.activePage, marker = p?.qaMarker(part)
            if (!marker?.visible || !rootShell.studioMouse) return false
            const x = marker.width/2, y = marker.height/2, mouse = rootShell.studioMouse
            return mouse.mousePress(marker, x, y, Qt.LeftButton, Qt.NoModifier, 0)
                && mouse.mouseRelease(marker, x, y, Qt.LeftButton, Qt.NoModifier, 0)
        }
        function activateTile(group: string, id: string): bool {
            const tile = controlCenter.activePage?.qaTile(group, id)
            if (!tile) return false
            tile.activate()
            return true
        }
        function geometry(): string {
            const p = controlCenter.activePage, m = p?.qaMarker("stats")
            if (!m?.visible || !p.qaRatio()) return "{}"
            const ratio = p.qaRatio()
            return JSON.stringify({widget:p.widget, tab:p.tab, section:p.section, module:p.currentModule,
                marker:[m.x/ratio,m.y/ratio,m.width/ratio,m.height/ratio],
                surface:[statsPanel.resolveX(),statsPanel.resolveY(),statsPanel.surfaceWidth,statsPanel.surfaceHeight],
                grid:p.qaGridBounds(), output:[p.previewScreen.width, p.previewScreen.height],
                order:BarConfig.moduleOrder, corner:WidgetConfig.statsPosition,
                width:p.width, groups:p.gridNavigation.groups.map(g=>Array.from({length:g.count},(_,i)=>{
                    const tile=g.itemAt(i), left=p.contentItem.mapFromItem(tile,0,0).x
                    return [left, left+tile.width]
                }))})
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires a disposable compositor")
class InspectorTests(unittest.TestCase):
    def test_map_hit_projection_module_transfer_and_reflow(self):
        fixture = display.BarEdgesTests()
        fixture.setUp()  # includes the production-session isolation guard
        self.addCleanup(fixture.doCleanups)
        shell = Path(fixture.shell)
        display.inject(shell, "    id: rootShell\n", SHELL_PROBE)
        display.inject(shell.parent / "controlcenter/CCLayoutStudioPage.qml",
                       "    id: studio\n", PAGE_PROBE)

        def call(*args):
            return fixture.call(*args, target="testlayoutinspector")

        def wait(predicate, label):
            return display.until(lambda: json.loads(call("geometry")), lambda d: bool(d) and predicate(d), label)

        def tile(group, key):
            self.assertEqual(call("activateTile", group, key), "true", (group, key))

        def fits(s):
            return all(-1 <= left <= right <= s["width"] + 1
                       for group in s["groups"] for left, right in group)

        with fixture.shell_session():
            self.assertEqual(call("prepare"), "true")
            initial = wait(lambda d: d["surface"][2] > 4 and fits(d), "initial layout")
            self.assertEqual(initial["grid"], [0, 0, *initial["output"]])
            self.assertEqual(call("clickMarker", "stats"), "true")
            wait(lambda d: d["widget"] == "stats" and d["tab"] == "widgets", "map hit selects inspector")
            tile("corner", "bottom-right")
            for scale in ("1.5", "1.0"):
                call("scale", scale)
                s = wait(lambda d: d["corner"] == "bottom-right" and fits(d)
                         and all(abs(x-y) < 0.1 for x,y in zip(d["marker"],d["surface"])),
                         "live desktop-to-map projection and responsive control bounds")
                self.assertGreater(s["surface"][0], 0)
                self.assertGreater(s["surface"][1], 0)
            tile("tab", "bar")
            tile("section", "left")
            tile("mod", "workspaces")
            tile("order", "next")
            wait(lambda d: d["order"]["left"][1] == "workspaces", "move inside section")
            tile("move", "center")
            wait(lambda d: d["section"] == "center" and d["module"] == "workspaces"
                 and "workspaces" in d["order"]["center"] and "workspaces" not in d["order"]["left"] and fits(d),
                 "selection follows cross-section move")




# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()

if __name__ == "__main__":
    unittest.main()
