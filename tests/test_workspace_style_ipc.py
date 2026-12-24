"""Exercise the complete shell and real CC tiles, not a reconstruction of bar layout."""
import itertools
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display


HOOK = '''
    IpcHandler {
        target: "workspacestyleqa"
        function pick(style: string): bool {
            for (const group of controlCenter.activePage?.gridNavigation?.groups ?? []) {
                for (let i=0; i<group.count; ++i) {
                    const tile = group.itemAt(i)
                    if (tile?.modelData?.id === style) { tile.activate(); return true }
                }
            }
            return false
        }
        function inputs(theme: string, zoom: real, edge: string): void {
            Theme.uiStyle = theme
            Theme.sheenEnabled = false
            FontConfig.savedScale = zoom
            BarConfig.setPosition(edge)
            const out = mainPanel.screen?.name ?? ""
            NiriService.handleNiriEvent({WorkspacesChanged:{workspaces:[
                {id:701,idx:1,is_active:true,name:"Studio",output:out},
                {id:702,idx:12,is_urgent:true,output:out},
                {id:703,idx:123,output:out}, {id:704,idx:124,output:out}]}})
            NiriService.handleNiriEvent({WindowsChanged:{windows:[{id:9001,workspace_id:703}]}})
        }
        function state(): string {
            const cells = []
            function visit(node) {
                if (!node) return
                if (node instanceof WorkspaceIndicator) {
                    cells.push([node.workspaceIndex,node.variant,node.current,node.urgent,node.occupied,
                                node.vertical,node.visible,node.width,node.height,node.numberSize,
                                node.children.some(child => child instanceof Text && child.visible && child.truncated)])
                } else for (const child of node.children) visit(child)
            }
            visit(BarConfig.vertical ? sideRailLoader.item?.itemFor("workspaces") : wsIsland)
            return JSON.stringify({style:BarConfig.workspaceStyle,theme:Theme.renderStyle,
                scale:FontConfig.scale,edge:BarConfig.position,cells:cells})
        }
    }
'''


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class WorkspaceStyleTests(unittest.TestCase):
    def test_style_tiles_live_workspaces_all_edges_and_reload(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        shell.use_fixture_stream()
        display.inject(Path(shell.shell), "    id: rootShell\n", HOOK)
        cfg = json.loads(shell.config.read_text())
        cfg.pop("workspaceStyle", None)
        cfg["configVersion"] = 5
        shell.config.write_text(json.dumps(cfg))
        def call(*args):
            return shell.call(*args, target="workspacestyleqa")
        def state():
            return json.loads(call("state"))
        with shell.shell_session():
            shell.call("open", "bar", target="controlcenter")
            display.until(lambda: shell.call("pageReady", "bar"), lambda value: value == "true", "bar page")
            self.assertEqual(state()["style"], "pills", "migration of existing bar config")
            for style in ("pills", "beads", "tabs"):
                self.assertEqual(call("pick", style), "true")
                for theme, zoom, edge in itertools.product(("glass", "classic", "material"), (1, 1.5), display.EDGES):
                    with self.subTest(style=style, theme=theme, zoom=zoom, edge=edge):
                        call("inputs", theme, str(zoom), edge)
                        # The horizontal repeater still exists while the side rail is active.
                        # Reparenting/showing it and polishing text metrics take another frame.
                        # Wait for the presented state, not just four (possibly hidden) objects.
                        def presented(s):
                            return (s["style"] == style and s["theme"] == theme
                                    and s["edge"] == edge and s["scale"] == zoom and len(s["cells"]) == 4
                                    and all(cell[1] == style and cell[5] == (edge in ("left", "right"))
                                            and cell[6] and min(cell[7], cell[8]) >= 22
                                            and cell[9] <= cell[8] and not cell[10] for cell in s["cells"]))
                        current = display.until(state, presented, "visible, laid-out workspace delegates")
                        cells = sorted(current["cells"])
                        self.assertEqual([c[:5] for c in cells], [
                            [1,style,True,False,False], [12,style,False,True,False],
                            [123,style,False,False,True], [124,style,False,False,False]])
                        for _, _, _, _, _, vertical, visible, width, height, size, truncated in cells:
                            self.assertEqual(vertical, edge in ("left", "right"))
                            self.assertTrue(visible)
                            self.assertGreaterEqual(min(width,height), 22)
                            self.assertLessEqual(size, height)
                            self.assertFalse(truncated, "workspace index was elided")
            # The style is saved before the last orientation change; wait for
            # the last atomic write as well before terminating the process.
            display.until(lambda: json.loads(shell.config.read_text()),
                          lambda c: c.get("workspaceStyle") == "tabs" and c.get("position") == "right",
                          "saved workspace style and final bar edge")
        with shell.shell_session():
            display.until(state, lambda s: s["style"] == "tabs" and s["edge"] == "right", "workspace style after restart")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
