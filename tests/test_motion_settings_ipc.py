"""Real Settings navigation, persisted motion controls and a finite live preview."""
import itertools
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
        target: "motionpageqa"
        function configure(style: string, scale: real, light: bool, language: string): void {
            Theme.setUiStyle(style)
            FontConfig.setScale(scale)
            I18n.select(language)
            Theme.matugenColors = light
                ? {bg:"#f4f1f8",surface:"#e5dfeb",surface1:"#d8d0e0",fg:"#24212a",fgMuted:"#51495b",accent:"#76559d",accent2:"#665a80"}
                : {bg:"#1e1e2e",surface:"#313244",surface1:"#45475a",fg:"#cdd6f4",fgMuted:"#a6adc8",accent:"#89b4fa",accent2:"#b4befe"}
        }
        function activate(id: string): bool {
            const nav = controlCenter.activePage?.gridNavigation
            if (!nav) return false
            for (let i=0; i<nav.count; ++i) {
                const item = nav.itemAt(i)
                if (item?.objectName === id && item.enabled) {
                    controlCenter.navZone = "content"
                    controlCenter.contentFocusIndex = i
                    controlCenter.activateFocused()
                    return true
                }
            }
            return false
        }
        function searchResult(query: string): string {
            controlCenter.openSearch(query)
            const item = controlCenter.searchResults[0]
            if (!item) return ""
            controlCenter.gotoSearchResult(item.page)
            return item.page
        }
        function launcherResults(query: string): string {
            return JSON.stringify(appLauncher.settingsResults(query,true))
        }
        function state(): string {
            const page = controlCenter.activePage
            const nav = page?.gridNavigation
            const r = (item) => [item.x,item.y,item.width,item.height]
            return JSON.stringify({style:Theme.renderStyle, scale:FontConfig.scale,
                light:Theme.materialLight, lang:I18n.language, page:controlCenter.currentPage,
                ready:controlCenter.visible && !!page && page.height > 0 && nav?.count > 0,
                profile:Theme.motionProfile, speed:Theme.motionSpeed,
                enabled:Theme.sheenEnabled, effective:Theme.motionEnabled, reduced:Theme.motionReduced,
                duration:Theme.motionEnter, preview:page?.previewRunning ?? false,
                position:page?.previewPosition ?? 0, opacity:page?.previewOpacity ?? 0,
                previewDuration:page?.previewDuration ?? 0, pageRect:page ? r(page) : [],
                nav:Array.from({length:nav?.count || 0}, (_,i)=>nav.itemAt(i)?.objectName || ""),
                geometry:Array.from({length:nav?.count || 0}, (_,i)=>{
                    const item=nav.itemAt(i)
                    if (!item || !page) return null
                    const point=item.mapToItem(page,0,0)
                    return [point.x,point.y,item.width,item.height]
                }) })
        }
    }
"""

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Quickshell session")
class MotionSettingsTests(unittest.TestCase):
    def setUp(self):
        self.fixture = display.BarEdgesTests("runTest")
        self.addCleanup(self.fixture.doCleanups)
        self.fixture.setUp()
        self.fixture.use_fixture_stream()
        display.inject(Path(self.fixture.shell), "    id: rootShell\n", HOOK)
        self.call = lambda *args: self.fixture.call(*args, target="motionpageqa")
        self.state = lambda: json.loads(self.call("state"))
        self.config = Path(self.fixture.shell).parent / "ui-style.json"

    def page(self, route):
        self.fixture.call("open", route, target="controlcenter")
        display.until(self.state, lambda s:s["ready"] and s["page"] == route, route)

    def activate(self, id):
        self.assertEqual(self.call("activate",id),"true",f"real control {id}")

    def saved(self):
        try:
            return json.loads(self.config.read_text())
        except (ValueError, FileNotFoundError):
            return {}

    def test_motion_route_controls_and_persistence(self):
        with self.fixture.shell_session():
            self.page("colors")
            self.activate("colors-animation-settings")
            display.until(self.state,lambda s:s["ready"] and s["page"]=="animations","Colors link")
            for query in ("анимации интерфейса","animation speed","reduced motion","эффекты"):
                self.assertEqual(self.call("searchResult",query),"animations",query)
                self.assertIn("animations",[item.get("pageId") for item in json.loads(self.call("launcherResults",query))],query)
            self.activate("motion-reset")
            s = display.until(self.state, lambda s:s["profile"]=="standard" and s["speed"]==1 and s["enabled"], "defaults")
            default_duration=s["duration"]
            self.activate("motion-speed-2")
            display.until(self.state,lambda s:s["speed"]==2 and s["duration"] < default_duration,"2x speed")
            self.activate("motion-profile-expressive")
            display.until(self.state,lambda s:s["profile"]=="expressive","expressive")
            display.until(self.saved,lambda s:s.get("motionProfile")=="expressive" and s.get("motionSpeed")==2,"saved motion")
            self.activate("motion-speed-0.5")
            display.until(self.state,lambda s:s["speed"]==0.5 and s["duration"]>default_duration,"slower motion")
            self.activate("motion-replay")
            display.until(self.state,lambda s:s["preview"] and 0<=s["position"]<1.1,"running preview")
            display.until(self.state,lambda s:not s["preview"] and s["position"]==1,"one-shot preview finishes")
            self.activate("motion-speed-2")
            self.activate("motion-profile-reduced")
            display.until(self.state,lambda s:s["profile"]=="reduced" and not s["effective"] and s["reduced"] and s["duration"]==0 and not s["preview"],"reduced")
            self.activate("motion-replay")
            s=self.state()
            self.assertEqual((s["position"],s["opacity"],s["preview"]),(1,1,False))
            self.activate("motion-profile-calm")
            display.until(self.state,lambda s:s["effective"] and s["profile"]=="calm","calm")
            self.activate("motion-master")
            display.until(self.state,lambda s:not s["enabled"] and not s["effective"] and not s["preview"],"master disabled")
            display.until(self.saved,lambda s:s.get("sheenEnabled")==False and s.get("motionProfile")=="calm" and s.get("motionSpeed")==2,"persisted master")
        with self.fixture.shell_session():
            self.page("animations")
            display.until(self.state,lambda s:not s["enabled"] and s["profile"]=="calm" and s["speed"]==2,"reload")
            self.activate("motion-reset")
            display.until(self.saved,lambda s:s.get("sheenEnabled")==True and s.get("motionProfile")=="standard" and s.get("motionSpeed")==1,"reset persisted")

    def test_motion_page_styles_fonts_and_preview(self):
        frames=os.getenv("FENESTRA_MOTION_FRAMES")
        with self.fixture.shell_session():
            self.page("animations")
            for style,scale,light in itertools.product(("classic","material","glass"),(1,1.5),(False,True)):
                with self.subTest(style=style,scale=scale,light=light):
                    lang="ru" if light else "en"
                    self.call("configure",style,str(scale),str(light).lower(),lang)
                    s=display.until(self.state,lambda s:s["ready"] and (s["style"],s["scale"],s["light"],s["lang"])==(style,scale,light,lang),"appearance matrix")
                    ids=s["nav"]
                    self.assertIn("motion-master",ids)
                    self.assertIn("motion-profile-reduced",ids)
                    self.assertIn("motion-speed-2",ids)
                    self.assertEqual(len([id for id in ids if id.startswith("motion-profile-")]),4)
                    self.assertEqual(len([id for id in ids if id.startswith("motion-speed-")]),5)
                    for rect in s["geometry"]:
                        self.assertIsNotNone(rect)
                        self.assertGreater(rect[2],0)
                        self.assertGreater(rect[3],0)
                        self.assertGreaterEqual(rect[0],-2)
                        self.assertLessEqual(rect[0]+rect[2],s["pageRect"][2]+2)
                    self.activate("motion-replay")
                    display.until(self.state,lambda s:not s["preview"] and s["position"]==1 and s["opacity"]==1,"finite preview")
                    if frames and shutil.which("grim"):
                        time.sleep(.25)
                        name=f"motion-{style}-{scale}-{'light' if light else 'dark'}.png"
                        subprocess.run(["grim",str(Path(frames)/name)],env=self.fixture.env,check=True,capture_output=True,timeout=8)
            self.fixture.call("open","colors",target="controlcenter")
            self.assertEqual(self.state()["page"],"colors")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
