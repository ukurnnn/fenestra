"""Private Wayland visual geometry matrix for existing search/overview surfaces."""
import itertools
import json
import os
from pathlib import Path
import shutil
import subprocess
import time
import unittest

import test_bar_edges_ipc as bar
from qml_fixture import niri_fixture

LAUNCHER = """
    function qaState(): var {
        const rect = i => [i.x, i.y, i.width, i.height]
        return {panel:rect(launcherBox), hints:rect(prefixHints), hintCount:prefixHints.children.filter(c => c.text !== undefined).length,
                list:rect(resultsList), shown:visible, matches:displayItems.length}
    }
"""
OVERVIEW = """
    function qaState(): var {
        const rect = i => [i.x, i.y, i.width, i.height]
        return {panel:rect(panel), shown:visible, matches:matches.length, rail:rect(workspaceRail), list:rect(choices)}
    }
"""
HOOK = """
    IpcHandler {
        target: "visualqa"
        function configure(style: string, light: bool, scale: real, lang: string): void {
            Theme.sheenEnabled = false
            Theme.setUiStyle(style)
            FontConfig.setScale(scale)
            I18n.language = lang
            Theme.matugenColors = light
                ? {bg:"#eff1f5",surface:"#e6e9ef",surface1:"#ccd0da",overlay:"#9ca0b0",fg:"#4c4f69",fgMuted:"#5c5f77",accent:"#1e66f5",accent2:"#7287fd"}
                : {bg:"#1e1e2e",surface:"#313244",surface1:"#45475a",overlay:"#6c7086",fg:"#cdd6f4",fgMuted:"#a6adc8",accent:"#89b4fa",accent2:"#b4befe"}
        }
        function sample(surface: string): string {
            return JSON.stringify(surface === "launcher" ? appLauncher.qaState() : overviewLoader.item?.qaState() || {})
        }
        function populate(): void {
            NiriService.allWorkspaces = [
                {id: 1, idx: 1, name: "Development", output: mainPanel.screen.name, is_active:true, is_focused:true},
                {id: 2, idx: 2, name: "Documents", output: mainPanel.screen.name}
            ]
            NiriService.setWindows([
                {id:21,title:"Project dashboard — Fenestra",app_id:"firefox",workspace_id:1,is_focused:true},
                {id:22,title:"Terminal session",app_id:"kitty",workspace_id:1},
                {id:23,title:"Notes and documentation",app_id:"org.gnome.TextEditor",workspace_id:2}
            ])
            appLauncher.allApps = [
                {id:"firefox",name:"Firefox",icon:"firefox",genericName:"Web browser"},
                {id:"kitty",name:"Kitty",icon:"kitty",genericName:"Terminal"},
                {id:"notes",name:"Notes",icon:"accessories-text-editor",genericName:"Text editor"},
                {id:"files",name:"Files",icon:"folder",genericName:"File manager"}
            ]
            if (appLauncher.visible) appLauncher.filterApps("")
        }
    }
    PanelWindow {
        anchors { top:true; bottom:true; left:true; right:true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "fenestra-qa-backdrop"
        mask: Region {}
        color:"#27384f"
    }
"""
@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class LauncherOverviewVisualTests(unittest.TestCase):
    def test_existing_surfaces(self):
        fixture=bar.BarEdgesTests()
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        shell=Path(fixture.shell).parent
        bar.inject(shell/"AppLauncher.qml", "    id: launcher\n", LAUNCHER)
        bar.inject(shell/"WorkspaceOverview.qml", "    id: root\n", OVERVIEW)
        bar.inject(Path(fixture.shell), "    id: rootShell\n", HOOK)
        niri_fixture(fixture.env, Path(fixture.env["HOME"]))
        for name, changes in (("widget-config", dict(clocksEnabled=False, statsEnabled=False)),
                              ("dock-config", dict(enabled=False))):
            defaults=json.loads((shell/(name+".default.json")).read_text())
            (shell/(name+".json")).write_text(json.dumps({**defaults, **changes}))
        # Avoid async initial palette migration superseding the fixture's test colors.
        (shell/"matugen-colors.json").write_bytes((shell/"matugen-colors.default.json").read_bytes())
        out=os.getenv("FENESTRA_LAUNCHER_OVERVIEW_FRAMES")
        if out: Path(out).mkdir(parents=True,exist_ok=True)
        def call(*args): return fixture.call(*args, target="visualqa")
        def state(surface): return json.loads(call("sample",surface))
        with fixture.shell_session():
            for style, light, scale in itertools.product(("classic","material","glass"),("false","true"),("1","1.5")):
                call("configure",style,light,scale,"ru" if scale=="1.5" else "en")
                for surface, target in (("launcher","launcher"),("overview","workspaceoverview")):
                    with self.subTest(style=style, light=light,scale=scale,surface=surface):
                        fixture.call("toggle",target=target)
                        def populated():
                            call("populate")
                            return state(surface)
                        s=bar.until(populated,lambda q:q.get("shown") and q.get("matches",0)>=3
                                    and min(q.get("list",[0]*4)[2:])>20,
                                    surface+" populated")
                        self.assertGreater(s["panel"][2],200)
                        self.assertGreater(s["panel"][3],150)
                        if surface=="launcher":
                            self.assertEqual(s["hintCount"],7)
                            self.assertGreater(s["hints"][3],0)
                            self.assertGreater(s["list"][3],60)
                        else:
                            self.assertGreater(s["rail"][2],50)
                        if out and shutil.which("grim"):
                            time.sleep(.15)
                            subprocess.run(["grim",str(Path(out)/f"{surface}-{style}-{light}-{scale}.png")],
                                           env=fixture.env,check=True,timeout=6)
                        fixture.call("toggle",target=target)
            self.assertNotIn("TypeError",fixture.log.read_text())


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
