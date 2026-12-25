"""Navigation chrome and actual Settings search on an isolated Wayland display."""
import itertools
import json
import os
from pathlib import Path
import shutil
import subprocess
import unittest

import test_bar_edges_ipc as display

HOOK = """
    IpcHandler {
        target: "settingsnavqa"
        function configure(style: string, scale: real, light: bool, language: string): void {
            Theme.setUiStyle(style)
            FontConfig.setScale(scale)
            I18n.select(language)
            Theme.matugenColors = light
                ? {bg:"#f4f1f8",surface:"#e5dfeb",surface1:"#d8d0e0",fg:"#24212a",fgMuted:"#51495b",accent:"#76559d",accent2:"#665a80"}
                : {bg:"#1e1e2e",surface:"#313244",surface1:"#45475a",fg:"#cdd6f4",fgMuted:"#a6adc8",accent:"#89b4fa",accent2:"#b4befe"}
        }
        function activeVisible(): bool {
            for (let i=0; i<navRows.count; ++i) {
                const item = navRows.itemAt(i)
                if (item && !item.modelData.group && item.modelData.id === root.currentPage)
                    return item.height > 0 && item.y >= navFlick.contentY - 1
                        && item.y + item.height <= navFlick.contentY + navFlick.height + 1
            }
            return false
        }
        function state(): string {
            const row = (item) => [item.x,item.y,item.width,item.height]
            return JSON.stringify({style:Theme.renderStyle, scale:FontConfig.scale,
                light:Theme.materialLight, lang:I18n.language, page:root.currentPage,
                reading:panel.readingSurface && panel.materialKind === "panel", nativeGlass:root.useGlassLayer,
                glassFallback:panel.glass && !panel.nativeBackdrop
                    && Math.abs(panel.glassCoverage - Theme.glassFallbackPanelCoverage) < 0.006,
                ready:root.visible && !!root.activePage && root.activePage.height > 0 && panel.scale === 1,
                panel:row(panel), header:row(headerRow), search:row(searchBox), quick:row(quickGrid),
                area:row(pageArea), content:row(contentCol), esc:row(escHint),
                buttons:Array.from({length:quickGrid.count}, (_, i)=>row(quickGrid.itemAt(i))),
                sections:root.pages.map(p=>p.id), query:root.searchQuery,
                results:root.searchResults.map(p=>({page:p.page,label:p.label}))})
        }
        function openFirst(): string {
            if (root.searchResults.length) root.gotoSearchResult(root.searchResults[0].page)
            return root.currentPage
        }
    }
"""

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Quickshell session")
class SettingsNavigationPolish(unittest.TestCase):
    def setUp(self):
        self.fixture = display.BarEdgesTests("runTest")
        self.addCleanup(self.fixture.doCleanups)
        self.fixture.setUp()
        self.fixture.use_fixture_stream()
        display.inject(Path(self.fixture.shell).parent / "ControlCenter.qml", "    id: root\n", HOOK)
        self.call = lambda *args: self.fixture.call(*args, target="settingsnavqa")
        self.state = lambda: json.loads(self.call("state"))

    def page(self, route):
        self.fixture.call("open", route, target="controlcenter")
        display.until(self.state, lambda s:s["ready"] and s["page"] == route, route)

    def test_routes_and_search(self):
        with self.fixture.shell_session():
            self.page("network")
            for route in self.state()["sections"]:
                self.page(route)
            for lang in ("ru", "en"):
                self.call("configure", "classic", "1", "false", lang)
                cases = {
                    "Fenestra updates":"shellupdates", "updates fenestra":"shellupdates",
                    "control center":"general", "центр управления":"general",
                    "scheme-monochrome":None,
                    "пароль Wi-Fi":"network"
                }
                if lang == "ru":
                    cases["сохраненные сети"]="network"
                for query, route in cases.items():
                    with self.subTest(lang=lang, query=query):
                        self.fixture.call("search", query, target="controlcenter")
                        s=display.until(self.state, lambda s:s["query"] == query, query)
                        if route is None:
                            self.assertEqual(s["results"], [])
                            continue
                        self.assertTrue(s["results"], s)
                        self.assertEqual(s["results"][0]["page"], route)
                        self.assertEqual(self.call("openFirst"), route)
                        self.assertEqual(self.state()["query"], "")

    def test_compact_chrome_and_full_output_frames(self):
        with self.fixture.shell_session():
            self.page("fonts")
            frames = os.getenv("FENESTRA_SETTINGS_NAV_FRAMES")
            for style, scale, light in itertools.product(("classic", "material", "glass"), (1, 1.5), (False, True)):
                with self.subTest(style=style,scale=scale,light=light):
                    language = "ru" if light else "en"
                    self.call("configure", style, str(scale), str(light).lower(), language)
                    def settled(s):
                        return s["ready"] and (s["style"],s["scale"],s["light"],s["lang"]) == (style,scale,light,language) and s["quick"][3] > 0 and s["esc"][1]+s["esc"][3] <= s["panel"][3]-12+2
                    s = display.until(self.state, settled, "chrome matrix")
                    display.until(lambda:self.call("activeVisible"), lambda value:value == "true", "active sidebar row visible")
                    self.assertTrue(s["reading"], "Settings must use the shared reading material")
                    self.assertEqual(s["glassFallback"], style == "glass" and not s["nativeGlass"])
                    self.assertEqual(len(s["buttons"]), 5)
                    for button in s["buttons"]:
                        self.assertTrue(display.within(button, [0,0,s["quick"][2],s["quick"][3]],epsilon=2),s)
                        self.assertGreaterEqual(button[3], 30)
                    self.assertLessEqual(s["quick"][3], 42)
                    self.assertGreater(s["area"][3], 200)
                    self.assertLessEqual(s["esc"][1]+s["esc"][3], s["panel"][3]-12+2)
                    if frames and shutil.which("grim"):
                        # Wait for the final header/sidebar positioning animation.
                        import time
                        time.sleep(.45)
                        path=Path(frames) / f"settings-{style}-{scale}-{'light' if light else 'dark'}.png"
                        subprocess.run(["grim",str(path)],env=self.fixture.env,check=True,capture_output=True,timeout=8)
