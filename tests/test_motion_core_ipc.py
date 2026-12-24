"""Exercise the actual Theme singleton, file migration, live reload and scenarios."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display

HOOK = """
    IpcHandler {
        target: "motionqa"
        function snapshot(): string {
            return JSON.stringify({master:Theme.sheenEnabled, enabled:Theme.motionEnabled,
                reduced:Theme.motionReduced, material:Theme.materialMotion,
                profile:Theme.motionProfile, speed:Theme.motionSpeed,
                intensity:Theme.motionIntensity, overshoot:Theme.motionOvershoot,
                hover:Theme.tileHoverScale, press:Theme.tilePressScale,
                durations:[Theme.motionFeedback,Theme.motionExit,Theme.motionEnter,
                           Theme.motionLayout,Theme.motionPalette,Theme.materialSpatial,
                           Theme.materialFast,Theme.materialFade],
                scenario:AutomationService.reduceMotion, scenarioReady:AutomationService.ready,
                monitor:mainPanel.screen?.name ?? "", style:Theme.renderStyle,
                bound:Theme.motionDuration(100000), invalid:Theme.motionDuration(NaN),
                negative:Theme.motionDuration(-10)})
        }
        function profile(id: string): void { Theme.setMotionProfile(id) }
        function speed(value: real): void { Theme.setMotionSpeed(value) }
        function invalidSpeed(): void { Theme.setMotionSpeed("invalid") }
        function master(on: bool): void { Theme.setSheenEnabled(on) }
        function reset(): void { Theme.resetMotion() }
        function style(id: string): void { Theme.setUiStyle(id) }
    }
"""
STANDARD = [140, 120, 200, 260, 250, 300, 220, 75]


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class MotionCoreTest(unittest.TestCase):
    def setUp(self):
        self.f = display.BarEdgesTests()
        self.f.setUp()
        self.addCleanup(self.f.doCleanups)
        shell = Path(self.f.shell).parent
        display.inject(Path(self.f.shell), "    id: rootShell\n", HOOK)
        self.ui = shell / "ui-style.json"
        self.auto = shell / "automation.json"
        self.ui.write_text(json.dumps({"uiStyleVersion": 6, "uiStyle": "material",
                                      "glassOpacity": .81, "sheenEnabled": False}))
        self.auto.write_text(json.dumps({"version": 1, "enabled": False, "rules": []}))
        self.f.env.pop("FENESTRA_NO_AUTOMATION", None)

    def call(self, *args):
        return self.f.call(*args, target="motionqa")

    def snapshot(self):
        return json.loads(self.call("snapshot"))

    @staticmethod
    def read(path):
        try:
            return json.loads(path.read_text())
        except (OSError, ValueError):
            return {}

    def wait(self, test, label):
        return display.until(self.snapshot, test, label)

    def saved(self, test, label):
        return display.until(lambda: self.read(self.ui), test, label)

    def assert_reduced(self, state):
        self.assertFalse(state["enabled"] or state["material"])
        self.assertEqual(state["durations"], [0] * len(STANDARD))
        self.assertEqual((state["intensity"], state["overshoot"], state["hover"], state["press"]), (0, 0, 1, 1))

    def test_migration_bounds_profiles_scenario_and_reload(self):
        with self.f.shell_session():
            migrated = self.saved(lambda d: d.get("uiStyleVersion")==7, "v6 migrated")
            self.assertEqual((migrated["motionProfile"],migrated["motionSpeed"],migrated["sheenEnabled"]), ("standard",1,False))
            self.assertEqual(migrated["glassOpacity"], .81)
            self.assert_reduced(self.wait(lambda s:s["style"]=="material" and not s["master"],"legacy master off"))
            self.call("master","true")
            s=self.wait(lambda s:s["enabled"] and s["material"],"standard enabled")
            self.assertEqual(s["durations"], STANDARD)
            self.assertEqual((s["intensity"],s["overshoot"],s["bound"],s["invalid"],s["negative"]), (1,.7,1200,0,0))
            for profile,factor,intensity,overshoot in (("calm",.90,.55,.20),("standard",1,1,.70),("expressive",1.12,1.30,1.10)):
                self.call("profile",profile)
                for speed in (.5,1,2):
                    self.call("speed",str(speed))
                    s=self.wait(lambda q:q["profile"]==profile and q["speed"]==speed,"motion prefs")
                    expected=[int(x*factor/speed+.5) for x in STANDARD]
                    self.assertEqual(s["durations"],expected,(profile,speed))
                    self.assertAlmostEqual(s["intensity"],intensity)
                    self.assertAlmostEqual(s["overshoot"],overshoot)
                    self.assertGreaterEqual(s["press"],.95)
                    self.assertLessEqual(s["hover"],1.02)
            self.call("speed","-999")
            self.wait(lambda q:q["speed"]==.5, "lower speed bound")
            self.call("speed","999")
            self.wait(lambda q:q["speed"]==2, "upper speed bound")
            self.call("invalidSpeed")
            self.wait(lambda q:q["speed"]==1, "invalid speed defaults")
            self.call("profile","reduced")
            s=self.wait(lambda q:q["reduced"] and q["master"], "reduced profile")
            self.assert_reduced(s)
            self.call("master","false")
            self.call("profile","expressive")
            self.assert_reduced(self.wait(lambda q:q["profile"]=="expressive" and not q["master"],"profile won't turn on master"))
            self.call("speed","1.5")
            self.call("master","true")
            s=self.wait(lambda q:q["enabled"] and q["speed"]==1.5 and q["scenarioReady"] and q["monitor"],"master resumed")
            self.saved(lambda d:d.get("motionSpeed")==1.5 and d.get("motionProfile")=="expressive","saved preferences")
            # Actual scenario file watch and rule evaluation, not a fake flag.
            before=self.ui.read_bytes()
            rule={"id":"motion-qa","enabled":True,"trigger":"monitor","value":s["monitor"],"action":"reduce-motion"}
            self.auto.write_text(json.dumps({"version":1,"enabled":True,"rules":[rule]}))
            self.assert_reduced(self.wait(lambda q:q["scenario"],"monitor reduce-motion scenario"))
            self.assertEqual(self.ui.read_bytes(),before)
            self.call("speed","0.75")
            self.call("profile","calm")
            self.assert_reduced(self.wait(lambda q:q["profile"]=="calm" and q["speed"]==.75 and q["scenario"],"preferences preserve scenario"))
            self.saved(lambda d:d.get("motionProfile")=="calm" and d.get("motionSpeed")==.75,"saved reduced-state preferences")
            self.auto.write_text(json.dumps({"version":1,"enabled":False,"rules":[rule]}))
            self.wait(lambda q:q["enabled"] and not q["scenario"],"scenario ended")
            self.call("master","false")
            self.saved(lambda d:d.get("sheenEnabled") is False,"saved master off")
        with self.f.shell_session():
            s=self.wait(lambda q:q["profile"]=="calm" and q["speed"]==.75 and not q["master"],"restored on restart")
            self.assert_reduced(s)
            # Live edited invalid fields are sanitized and rewritten safely.
            self.ui.write_text(json.dumps(dict(self.read(self.ui),motionProfile="unknown",motionSpeed=100)))
            self.saved(lambda d:d.get("motionProfile")=="standard" and d.get("motionSpeed")==1,"sanitized file")
            self.assert_reduced(self.wait(lambda q:q["profile"]=="standard" and q["speed"]==1,"sanitized state"))
            self.call("reset")
            self.assertEqual(self.wait(lambda q:q["enabled"] and q["speed"]==1,"reset")["durations"],STANDARD)
            self.call("style","classic")
            s=self.wait(lambda q:q["style"]=="classic","classic motion")
            self.assertEqual(s["durations"],STANDARD[:5]+[0]*3)
            self.assertFalse(s["material"])
            self.saved(lambda d:d.get("sheenEnabled") is True and d.get("motionProfile")=="standard","reset persisted")
        self.assertNotRegex(self.f.log.read_text(),r"TypeError|ReferenceError|Binding loop|Cannot set a duration")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
