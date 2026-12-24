"""Exercise profile preset and capture descriptions on the actual settings pages."""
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
        target: "profilecapturetext"
        function configure(zoom: real, lang: string): void {
            FontConfig.setScale(zoom)
            I18n.select(lang)
        }
        // A path is display data; no screenshot or real filesystem action is performed.
        function samplePath(enabled: bool): void {
            ScreenshotService.lastAvailable = false
            ScreenshotService.lastPath = enabled ? "/tmp/" + "sample-filename-".repeat(16) + ".png" : ""
        }
        function revealPresets(): void {
            const p=controlCenter.activePage, nav=p?.gridNavigation
            if (controlCenter.currentPage !== "profiles" || !nav) return
            for (let i=0; i<nav.count; i++) {
                const t=nav.itemAt(i)
                if (t?.modelData?.key==="work") {
                    p.contentY=Math.min(Math.max(0,p.contentHeight-p.height),Math.max(0,p.contentItem.mapFromItem(t,0,0).y-35))
                    return
                }
            }
        }
        function inspect(route: string): string {
            const p = controlCenter.activePage
            if (controlCenter.currentPage !== route || !p?.visible) return "{}"
            const seen = []
            const walk = function(item, f) {
                f(item)
                for (const child of item.children) walk(child, f)
            }
            if (route === "profiles") {
                walk(p, function(g) {
                    if (g.objectName !== "quick-profile-presets") return
                    for (let i=0; i<g.count; i++) {
                        const tile=g.itemAt(i)
                        if (!tile || !tile.visible || tile.width<=0 || tile.height<=0) continue
                        const texts=[]
                        walk(tile, function(t) {
                            if (!(t instanceof Text) || !t.visible || ![tile.text,tile.subtext].includes(t.text)) return
                            const b=t.mapToItem(tile,0,0,t.width,t.height)
                            texts.push({text:t.text, fit:!t.truncated && b.x>=0 && b.y>=0
                                && b.x+b.width<=tile.width+1 && b.y+b.height<=tile.height+1})
                        })
                        seen.push({id:tile.modelData.key, texts:texts, columns:g.columns})
                    }
                })
            } else {
                walk(p, function(t) {
                    if (t.objectName !== "capture-result-path") return
                    seen.push({text:t.text, fit:!t.truncated && t.contentWidth<=t.width+1,
                        expected:t.wrapMode === (p.hasResult ? Text.WrapAnywhere : Text.WrapAtWordBoundaryOrAnywhere),
                        result:p.hasResult})
                })
            }
            return JSON.stringify({style:Theme.renderStyle, scale:FontConfig.scale,
                                   language:I18n.language, rows:seen})
        }
    }
"""

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland/qs")
class ProfileCaptureTextTests(unittest.TestCase):
    def test_profile_labels_and_capture_words(self):
        session=display.BarEdgesTests("runTest")
        self.addCleanup(session.doCleanups)
        session.setUp()
        shell=Path(session.shell).parent
        for config, settings in [("ui-style", {"sheenEnabled":False}),
                                 ("widget-config", {"clocksEnabled":False,"statsEnabled":False}),
                                 ("dock-config", {"enabled":False})]:
            value=json.loads((shell/(config+".default.json")).read_text())
            (shell/(config+".json")).write_text(json.dumps({**value,**settings}))
        display.inject(shell/"shell.qml", "    id: rootShell\n", HOOK)
        out=Path(os.environ["FENESTRA_APPEARANCE_FRAMES"]) if os.getenv("FENESTRA_APPEARANCE_FRAMES") else None
        if out:
            out.mkdir(parents=True,exist_ok=True)
        with session.shell_session():
            for scale, language, style in product((1.0,1.5),("ru","en"),("glass","material","classic")):
                session.call("configure",str(scale),language,target="profilecapturetext")
                session.call("set",style,target="style")
                for route in ("profiles","capture"):
                    session.call("open", route, target="controlcenter")
                    def inspect():
                        return json.loads(session.call("inspect",route,target="profilecapturetext"))
                    def ready(s):
                        return s.get("style")==style and s.get("scale")==scale and s.get("language")==language and s.get("rows")
                    with self.subTest(scale=scale,language=language,style=style,route=route):
                        if route=="profiles":
                            state=display.until(inspect,lambda s:ready(s) and len(s["rows"])==4
                                                and all(len(r["texts"])==2 and all(t["fit"] for t in r["texts"]) for r in s["rows"]),
                                                "preset titles and complete subtitles",timeout=8)
                            self.assertEqual([r["id"] for r in state["rows"]], ["work","gaming","night","battery"])
                            if scale==1.5:
                                self.assertLessEqual(state["rows"][0]["columns"],2)
                        else:
                            session.call("samplePath","false",target="profilecapturetext")
                            display.until(inspect,lambda s:ready(s) and s["rows"][0]["fit"] and s["rows"][0]["expected"] and not s["rows"][0]["result"],
                                          "word-boundary empty-state wrap",timeout=8)
                            session.call("samplePath","true",target="profilecapturetext")
                            display.until(inspect,lambda s:ready(s) and s["rows"][0]["fit"] and s["rows"][0]["expected"] and s["rows"][0]["result"],
                                          "long file path wraps anywhere",timeout=8)
                            session.call("samplePath","false",target="profilecapturetext")
                        if out and shutil.which("grim") and scale==1.5:
                            if route=="profiles":
                                session.call("revealPresets",target="profilecapturetext")
                            time.sleep(.15)
                            subprocess.run(["grim","-s","1",str(out/f"{route}-{style}-{language}-{scale}.png")],
                                           env=session.env,check=True,timeout=6)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
