"""Appearance pages open and retain navigation controls across style and font scale."""
from itertools import product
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
        function configure(zoom: real, lang: string): void { FontConfig.setScale(zoom); I18n.select(lang) }
        function compose(): bool {
            const nav=controlCenter.activePage?.gridNavigation
            for (let i=0; nav && i<nav.count; i++) {
                const b=nav.itemAt(i)
                if (b?.objectName === "theme-compose") { b.activate(); return true }
            }
            return false
        }
        function inspect(route: string): string {
            const p = controlCenter.activePage, nav = p?.gridNavigation
            if (controlCenter.currentPage !== route || !p?.visible || !nav?.count) return "{}"
            const seen = []
            for (let i=0; i<nav.count; i++) {
                const item = nav.itemAt(i)
                if (!item) return "{}"
                const box = item.mapToItem(p, 0, 0, item.width, item.height)
                let labelsFit=true, labelCount=0
                if (item.objectName.startsWith("saved-theme-")) {
                    const walk=function(child) {
                        if (child instanceof Text && child.visible && [item.text,item.subtext].includes(child.text)) {
                            const r=child.mapToItem(item,0,0,child.width,child.height)
                            labelsFit=labelsFit && !child.truncated && r.x>=0 && r.y>=0
                                && r.x+r.width<=item.width+1 && r.y+r.height<=item.height+1
                            labelCount++
                        }
                        for (const c of child.children) walk(c)
                    }
                    walk(item)
                }
                seen.push({name:item.objectName, w:item.width,h:item.height,x:box.x,
                           labelsFit, labelCount})
            }
            return JSON.stringify({ width:p.width, height:p.height, found:seen, style:Theme.renderStyle,
                                    scale:FontConfig.scale, mode:controlCenter.colorMode, composing:p.composing ?? false,
                                    names:p.recipes?.names ?? [], language:I18n.language })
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
        shelf = Path(session.env["XDG_DATA_HOME"]) / "fenestra" / "studio"
        shelf.mkdir(parents=True)
        for name, recipe in [("Рабочая тема", {"style":"classic", "palette":"nord", "font":"JetBrainsMono Nerd Font","scale":1.0}),
                             ("Вечерняя тема", {"style":"glass", "palette":"rose-pine", "font":"Hack Nerd Font","scale":1.15})]:
            (shelf/(name+".fenestra-look.json")).write_text(json.dumps({"kind":"fenestra.theme-studio","version":1,**recipe}))
        display.inject(shell/"shell.qml", "    id: rootShell\n", HOOK)
        frames = Path(os.environ["FENESTRA_APPEARANCE_FRAMES"]) if "FENESTRA_APPEARANCE_FRAMES" in os.environ else None
        if frames:
            frames.mkdir(parents=True, exist_ok=True)
        with session.shell_session():
            full_cases = {(1.0, "material", "ru"), (1.5, "glass", "ru"), (1.5, "classic", "ru")}
            for scale, style, lang in product((1.0, 1.5), ("material", "glass", "classic"), ("ru", "en")):
                session.call("configure", str(scale), lang, target="appearanceqa")
                session.call("set", style, target="style")
                routes = ("colors", "fonts", "studio", "widgets", "layoutstudio", "appthemes") if (scale,style,lang) in full_cases else ("studio",)
                # Re-enter the shelf from another route even when two consecutive
                # combinations only test Studio, so collapse-on-leaving is checked.
                if routes == ("studio",):
                    session.call("open", "colors", target="controlcenter")
                for route in routes:
                    with self.subTest(scale=scale, style=style, language=lang, route=route):
                        session.call("open", route, target="controlcenter")
                        def ready():
                            return json.loads(session.call("inspect", route, target="appearanceqa"))
                        state = display.until(ready, lambda s:s.get("style")==style and s.get("scale")==scale
                                              and s.get("language")==lang and s.get("found") and all(x["w"] > 0 and x["h"] > 0 for x in s["found"]),
                                              route, timeout=12)
                        self.assertTrue(all(x["x"]>=-2 and x["x"]+x["w"]<=state["width"]+2 for x in state["found"]),state)
                        if route == "studio":
                            state = display.until(ready, lambda s:len(s.get("names",[]))==2
                                                  and len(s.get("found",[]))==6
                                                  and all(x["w"] > 0 and x["h"] > 0 for x in s["found"]),
                                                  "saved theme catalog", timeout=12)
                            self.assertFalse(state["composing"])
                            cards=[x for x in state["found"] if x["name"].startswith("saved-theme-")]
                            self.assertEqual(len(cards),2)
                            self.assertTrue(all(x["labelsFit"] and x["labelCount"]==2 for x in cards),state)
                            self.assertTrue(all(x["x"]>=-2 and x["x"]+x["w"]<=state["width"]+2 for x in state["found"]),state)
                            if frames and shutil.which("grim"):
                                time.sleep(.25)
                                subprocess.run(["grim","-s","1",str(frames/f"{style}-{scale}-{lang}-my-themes.png")],
                                               env=session.env,check=True,timeout=6)
                            self.assertEqual(session.call("compose", target="appearanceqa"), "true")
                            expanded = display.until(ready, lambda s:s.get("composing") and len(s.get("found", [])) >= 20
                                                     and all(x["w"] > 0 and x["h"] > 0 for x in s["found"]),
                                                     "expanded theme editor", timeout=12)
                            self.assertTrue(all(x["x"]>=-2 and x["x"]+x["w"]<=expanded["width"]+2 for x in expanded["found"]),expanded)
                        if frames and shutil.which("grim") and route in ("colors","widgets","studio","appthemes","layoutstudio"):
                            time.sleep(.25)
                            subprocess.run(["grim", "-s", "1", str(frames/f"{style}-{scale}-{lang}-{route}.png")],
                                           env=session.env, check=True, timeout=6)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
