"""Verify actual bar style cards keep their title, subtitle and icon inside at large text."""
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
        target: "barstylelabels"
        function configure(zoom: real, lang: string): void {
            FontConfig.setScale(zoom)
            I18n.select(lang)
        }
        function inspect(): string {
            const p = controlCenter.activePage, grid = p?.gridNavigation?.groups.find(group => group?.objectName === "bar-style-grid")
            if (controlCenter.currentPage !== "bar" || !p?.visible || grid?.count !== 4) return "{}"
            const seen = []
            const walk = function(item, f) {
                f(item)
                for (const child of item.children) walk(child, f)
            }
            for (let i=0; i<grid.count; i++) {
                const tile = grid.itemAt(i)
                if (!tile || tile.width<=0 || tile.height<=0) return "{}"
                const texts=[]
                walk(tile, function(t) {
                    if (!(t instanceof Text) || !t.visible || ![tile.text,tile.subtext,tile.icon].includes(t.text)) return
                    const b=t.mapToItem(tile,0,0,t.width,t.height)
                    texts.push({text:t.text, fit: !t.truncated && b.x>=0 && b.y>=0
                        && b.x+b.width<=tile.width+1 && b.y+b.height<=tile.height+1})
                })
                seen.push({id:tile.modelData.id, texts:texts})
            }
            return JSON.stringify({style:Theme.renderStyle, scale:FontConfig.scale,
                                   language:I18n.language, rows:seen})
        }
    }
"""

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland/qs")
class BarStyleLabelsTests(unittest.TestCase):
    def test_title_subtitle_and_icon_fit(self):
        session=display.BarEdgesTests("runTest")
        self.addCleanup(session.doCleanups)
        session.setUp()
        shell=Path(session.shell).parent
        defaults=json.loads((shell/"ui-style.default.json").read_text())
        (shell/"ui-style.json").write_text(json.dumps({**defaults,"sheenEnabled":False}))
        display.inject(shell/"shell.qml", "    id: rootShell\n", HOOK)
        out=Path(os.environ["FENESTRA_APPEARANCE_FRAMES"]) if os.getenv("FENESTRA_APPEARANCE_FRAMES") else None
        if out:
            out.mkdir(parents=True,exist_ok=True)
        with session.shell_session():
            session.call("open","bar",target="controlcenter")
            for scale, language, style in product((1.0,1.5),("ru","en"),("glass","material","classic")):
                session.call("configure",str(scale),language,target="barstylelabels")
                session.call("set",style,target="style")
                with self.subTest(scale=scale,language=language,style=style):
                    state=display.until(lambda:json.loads(session.call("inspect",target="barstylelabels")),
                                        lambda s:s.get("style")==style and s.get("scale")==scale
                                        and s.get("language")==language and all(len(row["texts"])==3 and all(t["fit"] for t in row["texts"]) for row in s.get("rows",[])),
                                        "all style labels fit", timeout=4)
                    self.assertEqual([row["id"] for row in state["rows"]], ["islands","dynamic","monolithic","full"])
                    if out and shutil.which("grim") and scale==1.5:
                        time.sleep(.15)
                        subprocess.run(["grim","-s","1",str(out/f"bar-style-{style}-{language}-{scale}.png")],
                                       env=session.env,check=True,timeout=6)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
