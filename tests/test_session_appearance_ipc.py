"""Appearance and Power use the real popup entry points. Never execute power actions."""
import json
import os
from pathlib import Path
import subprocess
import shutil
import time
import unittest

import test_bar_edges_ipc as display

GLOBAL = """
    IpcHandler {
        target: "popupdesign"
        function configure(style: string, light: bool, scale: real, edge: string, language: string): void {
            Theme.sheenEnabled = false
            FontConfig.setScale(scale); I18n.language = language
            BarConfig.setPosition(edge)
            Theme.setUiStyle(style)
            // Deterministic fixture palette, private profile backend and session.
            Theme.matugenColors = light ? {bg:"#faf5ed",surface:"#ede6db",surface1:"#ded7cf",overlay:"#827870",
                fg:"#2b241f",fgMuted:"#61564e",accent:"#a34729",accent2:"#756344",mauve:"#795879",
                red:"#ab3542",green:"#347354",yellow:"#715b25",orange:"#a44e25"} :
                {bg:"#172422",surface:"#21322e",surface1:"#2d423d",overlay:"#7c928b",
                fg:"#e3f0e9",fgMuted:"#a6bcb5",accent:"#80cab2",accent2:"#b7ccb2",mauve:"#b6b1d1",
                red:"#ef9d9a",green:"#7cc6a1",yellow:"#e2ce91",orange:"#dda584"}
            controlCenter.activeColorPreset = "wallpaper"
            PowerProfileService.available = true
            PowerProfileService.backend = "powerprofilesctl"; PowerProfileService.current = "balanced"
            PowerProfileService.profiles = ["power-saver", "balanced", "performance"]
        }
        function palette(name: string): void { controlCenter.activeColorPreset = name }
        function scenario(): void {
            AutomationService.config = {version:1, enabled:true, rules:[
                {id:"preview-monitor", enabled:true, trigger:"monitor", value:Quickshell.screens[0].name, action:"glass"}]}
        }
        function off(): void {
            PowerProfileService.available = false
            PowerProfileService.current = ""; PowerProfileService.backend = ""; PowerProfileService.statusMessage = ""
        }
    }
"""
POWER = """
    property int qaProfileWrites: 0
    property string qaProfile: ""
    function qaSelect(id) { qaProfile = id; qaProfileWrites++ }
    property int qaActionWrites: 0
    IpcHandler {
        target: "popupdesignpower"
        function focusProfile(index: int): bool {
            const option = profileOptions.itemAt(index)
            if (!option?.enabled) return false
            option.forceActiveFocus(Qt.TabFocusReason)
            return option.activeFocus
        }
        function state(): string {
            const rows = Array.from({length: rep.count}, (_, i) => {
                const a = rep.itemAt(i), p = a.mapToItem(body, 0, 0)
                return {name:a.Accessible.name, description:a.Accessible.description, rect:[p.x,p.y,a.width,a.height]}
            })
            return JSON.stringify({visible:root.visible, ready:root.revealProgress === 1,
                rect:[panel.x,panel.y,panel.width,panel.height], screen:[root.width,root.height],
                rows:rows, viewport:scroll.width, profile:profileSlider.visible,
                chosen:root.qaProfile, profileCount:profileSlider.profiles.length, profileWrites:root.qaProfileWrites, writes:root.qaActionWrites})
        }
    }
"""
THEME = """
    IpcHandler {
        target: "popupdesigntheme"
        function state(): string {
            return JSON.stringify({visible:root.visible, ready:root.revealProgress === 1,
                rect:[menuBox.x,menuBox.y,menuBox.width,menuBox.height], screen:[root.width,root.height],
                pickerFocus:menuBox.activeFocus,
                saved:Theme.uiStyle, scenario:AutomationService.style, automationReady:AutomationService.ready,
                mode:paletteLabel.mode, name:root.paletteName, label:paletteLabel.text, index:menuBox.focusIndex,
                current:Array.from({length:choicesRep.count}, (_,i)=>choicesRep.itemAt(i).current),
                names:Array.from({length:choicesRep.count}, (_,i)=>choicesRep.itemAt(i).Accessible.name)})
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires a private Wayland compositor and bus")
class SessionAppearanceTests(unittest.TestCase):
    def setUp(self):
        sh = display.BarEdgesTests("runTest")
        self.addCleanup(sh.doCleanups)
        sh.setUp()
        sh.use_fixture_stream()
        self.sh = sh
        src = Path(sh.shell).parent
        power = src / "PowerMenu.qml"
        raw = power.read_text()
        # Even a stray click cannot invoke PowerProfileService's governor writer,
        # a real lock, compositor logout, or system power transition.
        for marker, replacement in (("Quickshell.execDetached(cmd)", "root.qaActionWrites++"),
                                    ("PowerProfileService.setProfile(modelData)", "root.qaSelect(modelData)")):
            self.assertEqual(raw.count(marker), 1)
            raw = raw.replace(marker, replacement)
        power.write_text(raw)
        display.inject(power, "    id: root\n", POWER)
        display.inject(src / "ThemeMenu.qml", "    id: root\n", THEME)
        display.inject(Path(sh.shell), "    id: rootShell\n", GLOBAL)
        if os.getenv("FENESTRA_POPUP_DESIGN_CAPTURES"):
            main = Path(sh.shell)
            main.write_text(main.read_text().replace("precision: SystemClock.Seconds", "precision: SystemClock.Minutes", 1))
            (src / "widget-config.json").write_text(json.dumps(dict(
                json.loads((src / "widget-config.default.json").read_text()), clockShowSeconds=False)))

    def state(self, name):
        return json.loads(self.sh.call("state", target="popupdesign" + name))

    def capture(self, name):
        folder = os.getenv("FENESTRA_POPUP_DESIGN_CAPTURES")
        if folder:
            time.sleep(.15)
            subprocess.run(["grim", str(Path(folder) / (name + ".png"))], check=True,
                           env=self.sh.env, timeout=5, capture_output=True)

    def toggle(self, name, opening):
        self.sh.call("toggle", target={"theme": "thememenu", "power": "powermenu"}[name])
        return display.until(lambda: self.state(name), lambda s: s["ready"] if opening else not s["visible"], name)

    def test_styles_modes_scales_edges_and_state(self):
        edges = ("top", "bottom", "left", "right")
        full = os.getenv("FENESTRA_POPUP_DESIGN_MATRIX") == "full"
        with self.sh.shell_session():
            for i, style in enumerate(("glass", "material", "classic")):
                for j, light in enumerate((False, True)):
                    for k, scale in enumerate((1, 1.5)):
                        for edge in (edges if full else [edges[(i+j*2+k) % len(edges)]]):
                            language = "ru" if edge in ("bottom", "right") else "en"
                            self.sh.call("configure", style, str(light).lower(), str(scale), edge, language, target="popupdesign")
                            for name in ("theme", "power"):
                                s = self.toggle(name, True)
                                self.assertTrue(display.within(s["rect"], [0, 0, *s["screen"]]), (style, light, scale, edge, s))
                                if name == "theme":
                                    self.assertEqual(s["current"], [style == key for key in ("glass", "material", "classic")])
                                    self.assertEqual(len(set(s["names"])), 3)
                                    self.assertTrue(s["name"] and s["name"] in s["label"])
                                    self.assertEqual(s["mode"], ("Светлая" if light else "Тёмная") if language == "ru"
                                                     else ("Light" if light else "Dark"))
                                    self.sh.call("palette", "nord", target="popupdesign")
                                    display.until(lambda: self.state("theme"), lambda z: z["name"] == "Nord", "live palette name")
                                    self.sh.call("palette", "wallpaper", target="popupdesign")
                                    display.until(lambda: self.state("theme"), lambda z: z["name"] == s["name"], "restored palette")
                                else:
                                    self.assertEqual(len(s["rows"]), 5)
                                    self.assertTrue(all(r["name"] and r["description"] for r in s["rows"]))
                                    for row in s["rows"]:
                                        x, _, w, h = row["rect"]
                                        self.assertTrue(x >= -1 and x+w <= s["viewport"]+1 and h >= 38, s)
                                    self.assertTrue(s["profile"] and s["profileCount"] == 3)
                                    self.assertEqual(s["writes"]+s["profileWrites"], 0)
                                if edge == "top" and scale == 1 and style == "material":
                                    self.capture(name + ("-light" if light else "-dark"))
                                self.toggle(name, False)
            self.sh.call("off", target="popupdesign")
            self.assertFalse(self.toggle("power", True)["profile"])
            self.toggle("power", False)
        log = self.sh.log.read_text()
        issues = [line for line in log.splitlines() if any(file in line for file in
                  ("PowerMenu.qml", "ThemeMenu.qml", "SessionGlyph.qml", "SurfaceSample.qml"))
                  and any(w in line for w in ("Binding loop", "TypeError", "ReferenceError", "Unable to assign", "Cannot read"))]
        self.assertEqual(issues, [])

    def test_theme_keys_select_without_changing_palette_and_escape_cancels(self):
        if not shutil.which("wtype", path=self.sh.env["PATH"]):
            self.skipTest("keyboard fixture requires wtype")
        def key(k):
            subprocess.run(["wtype", "-s", "150", "-k", k, "-s", "100"], env=self.sh.env, check=True, timeout=5, capture_output=True)
        with self.sh.shell_session():
            self.sh.call("configure", "glass", "false", "1.5", "right", "ru", target="popupdesign")
            initial = self.toggle("theme", True)
            display.until(lambda: self.state("theme"), lambda s: s["pickerFocus"], "initial keyboard owner")
            key("End")
            display.until(lambda: self.state("theme"), lambda s: s["index"] == 2, "focus classic")
            key("Escape")
            display.until(lambda: self.state("theme"), lambda s: not s["visible"], "dismiss without applying")
            self.assertEqual(self.toggle("theme", True)["current"], [True, False, False])
            key("Down")
            display.until(lambda: self.state("theme"), lambda s: s["index"] == 1, "focus material")
            key("Return")
            display.until(lambda: self.state("theme"), lambda s: not s["visible"], "applied choice")
            selected = self.toggle("theme", True)
            self.assertEqual(selected["current"], [False, True, False])
            self.assertEqual(selected["label"], initial["label"])
            self.toggle("theme", False)
            self.toggle("power", True)
            self.assertEqual(self.sh.call("focusProfile", "0", target="popupdesignpower"), "true")
            key("Return")
            profile = display.until(lambda: self.state("power"), lambda s: s["profileWrites"] == 1, "profile keyboard activation")
            self.assertEqual(profile["chosen"], "power-saver")
            self.assertEqual(profile["writes"], 0)
            self.toggle("power", False)

    def test_enter_on_effective_scenario_style_leaves_preference_and_rule_alone(self):
        if not shutil.which("wtype", path=self.sh.env["PATH"]):
            self.skipTest("keyboard fixture requires wtype")
        def key(k):
            subprocess.run(["wtype", "-s", "150", "-k", k, "-s", "100"], env=self.sh.env,
                           check=True, timeout=5, capture_output=True)
        with self.sh.shell_session():
            self.sh.call("configure", "classic", "false", "1", "top", "en", target="popupdesign")
            display.until(lambda: self.state("theme"), lambda s: s["automationReady"], "scenario service ready")
            self.sh.call("scenario", target="popupdesign")
            display.until(lambda: self.state("theme"), lambda s: s["scenario"] == "glass", "active monitor scenario")
            style_file = Path(self.sh.shell).parent / "ui-style.json"
            original = style_file.read_bytes()
            opened = self.toggle("theme", True)
            self.assertEqual(opened["saved"], "classic")
            self.assertEqual(opened["current"], [True, False, False])
            self.assertEqual(opened["index"], 0, "keyboard cursor follows the active radio")
            key("Return")
            after = display.until(lambda: self.state("theme"), lambda s: not s["visible"], "dismiss active choice")
            self.assertEqual((after["saved"], after["scenario"]), ("classic", "glass"))
            self.assertEqual(style_file.read_bytes(), original)
            # Selecting a *different* row remains an intentional manual override.
            self.toggle("theme", True)
            key("Down"); key("Return")
            chosen = display.until(lambda: self.state("theme"), lambda s: not s["visible"], "apply explicit override")
            self.assertEqual((chosen["saved"], chosen["scenario"]), ("material", ""))


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
