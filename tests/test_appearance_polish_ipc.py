"""Appearance pages open and retain navigation controls across style and font scale."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import time
import unittest

import test_bar_edges_ipc as display

HOOK = """
    IpcHandler {
        target: "appearanceqa"
        function scale(zoom: real): void { FontConfig.setScale(zoom) }
        function inspect(route: string): string {
            const p = controlCenter.activePage, nav = p?.gridNavigation
            if (controlCenter.currentPage !== route || !p?.visible || !nav?.count) return "{}"
            const seen = []
            for (let i=0; i<nav.count; i++) {
                const item = nav.itemAt(i)
                if (!item) return "{}"
                const box = item.mapToItem(p, 0, 0, item.width, item.height)
                seen.push({name:item.objectName, w:item.width,h:item.height,x:box.x})
            }
            return JSON.stringify({ width:p.width, height:p.height, found:seen, style:Theme.renderStyle,
                                    scale:FontConfig.scale, mode:controlCenter.colorMode })
        }
    }
"""

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland/qs")
class AppearancePolishTests(unittest.TestCase):
    def test_appearance_pages(self):
        session = display.BarEdgesTests("runTest")
        self.addCleanup(session.doCleanups)
        session.setUp()
        shell = Path(session.shell).parent
        for config, settings in [("ui-style", {"sheenEnabled": False}),
                                 ("widget-config", {"clocksEnabled": False, "statsEnabled": False}),
                                 ("dock-config", {"enabled": False})]:
            value=json.loads((shell/(config+".default.json")).read_text())
            (shell/(config+".json")).write_text(json.dumps({**value, **settings}))
        display.inject(shell/"shell.qml", "    id: rootShell\n", HOOK)
        frames = Path(os.environ["FENESTRA_APPEARANCE_FRAMES"]) if "FENESTRA_APPEARANCE_FRAMES" in os.environ else None
        if frames:
            frames.mkdir(parents=True, exist_ok=True)
        with session.shell_session():
            for scale, style in ((1.0, "material"), (1.5, "glass"), (1.5, "classic")):
                session.call("scale", str(scale), target="appearanceqa")
                session.call("set", style, target="style")
                for route in ("colors", "fonts", "studio", "widgets", "layoutstudio", "appthemes"):
                    with self.subTest(scale=scale, style=style, route=route):
                        session.call("open", route, target="controlcenter")
                        def ready():
                            return json.loads(session.call("inspect", route, target="appearanceqa"))
                        state = display.until(ready, lambda s:s.get("style")==style and s.get("scale")==scale
                                              and s.get("found") and all(x["w"] > 0 and x["h"] > 0 for x in s["found"]),
                                              route, timeout=12)
                        self.assertTrue(all(x["x"]>=-2 and x["x"]+x["w"]<=state["width"]+2 for x in state["found"]),state)
                        if frames and shutil.which("grim") and route in ("colors","widgets","studio","appthemes","layoutstudio"):
                            time.sleep(.25)
                            subprocess.run(["grim", "-s", "1", str(frames/f"{style}-{scale}-{route}.png")],
                                           env=session.env, check=True, timeout=6)
