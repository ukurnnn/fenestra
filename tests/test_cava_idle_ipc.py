"""Count actual bar visualizer work for a deterministic 60 Hz CAVA byte stream."""
import json
import os
from pathlib import Path
import time
import unittest

import test_bar_edges_ipc as display


# The source is intentionally silent as an audio device: it only writes the
# documented CAVA ASCII frames to the same Process pipe that Fenestra uses.
CAVA = '''#!/usr/bin/env python3
from pathlib import Path
import os, signal, time
home = Path.home()
pid = os.getpid()
def stop(signum, frame):
    if (home / "slow-exit").exists():
        (home / f"stopping-{pid}").touch()
        until = time.monotonic() + 8
        while not (home / f"release-{pid}").exists() and time.monotonic() < until:
            time.sleep(.01)
    raise SystemExit(0)
signal.signal(signal.SIGTERM, stop)
with (home / "cava-starts").open("a") as started:
    print(pid, file=started)
i = 0
while True:
    if (home / "ordinary-exit").exists():
        raise SystemExit(45)
    mode = (home / "cava-mode").read_text().strip()
    if mode == "moving":
        levels = [((i * 43 + n * 17) % 224) + 32 for n in range(9)]
    else:
        levels = [int(mode)] * 9
    print(";".join(map(str, levels)) + ";", flush=True)
    time.sleep(1 / 60)
    i += 1
'''

HOOK = """
    property var mockPlaying: QtObject { property bool isPlaying: true }
    property var mockPaused: QtObject { property bool isPlaying: false }
    IpcHandler {
        target: "cavaqa"
        function playback(v: bool): void { mprisContent.player = v ? rootShell.mockPlaying : rootShell.mockPaused }
        function panel(v: bool): void { BarConfig.setEnabled(v) }
        function palette(mode: string, light: bool): void {
            Theme.uiStyle = mode
            Theme.matugenColors = Object.assign({}, Theme.matugenColors,
                {bg:light ? "#faf4e9" : "#17222a", fg:light ? "#171717" : "#ededed", accent:light ? "#bf2033" : "#4198f4",
                 red:light ? "#e35669" : "#b22a34", mauve:light ? "#7433a7" : "#9698db"})
        }
        function state(): string { return JSON.stringify(cavaRow.qaCava()) }
    }
"""
COUNTERS = """
    property int qaTicks: 0
    property int qaPaints: 0
    property int qaFrames: 0
    property string qaRed: ""
    function qaCava() {
        return {ticks:qaTicks, paints:qaPaints, frames:qaFrames, reader:cavaProc.running,
                tool:toolAvailable, active:active, pid:cavaProc.processId, red:qaRed, target:bars[0], levels:Array.from(smoothed), peaks:Array.from(peaks)}
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires a private Wayland display")
class CavaIdleTests(unittest.TestCase):
    def fixture(self):
        shell = display.BarEdgesTests()
        self.addCleanup(shell.doCleanups)
        shell.setUp()  # rejects a real session bus or login display
        shell.use_fixture_stream()
        config = Path(shell.shell).parent
        home = Path(shell.env["HOME"])
        modes = home / "cava-mode"
        def set_mode(value):
            new = modes.with_suffix(".new")
            new.write_text(value)
            new.replace(modes)

        set_mode("0")
        cava = home / "bin/cava"
        cava.write_text(CAVA)
        cava.chmod(0o755)
        display.inject(Path(shell.shell), "    id: rootShell\n", HOOK)
        component = config / "CavaModule.qml"
        # Run identical instrumentation on baseline or candidate. Keep even
        # the previous implementation's temporary cava config inside this test.
        body = component.read_text().replace("/tmp/qs-cava", str(home / "test-cava-config"))
        component.write_text(body)
        for marker, hook in (("    id: root\n", COUNTERS),
                             ("        onTriggered: {", "\n            root.qaTicks++"),
                             ("        onPaint: {", "\n            root.qaPaints++; root.qaRed = Theme.red.toString()"),
                             ("            onRead: line => {", "\n                root.qaFrames++")):
            display.inject(component, marker, hook)

        def call(*args):
            return shell.call(*args, target="cavaqa")

        def state():
            return json.loads(call("state"))

        return shell, home, call, state, set_mode

    def test_idle_plateau_decay_music_and_resume(self):
        shell, home, call, state, set_mode = self.fixture()

        def sample(label):
            a = state()
            time.sleep(.8)
            b = state()
            result = {k: b[k] - a[k] for k in ("frames", "ticks", "paints")}
            samples[label] = result
            return result

        samples = {}
        with shell.shell_session():
            display.until(state, lambda s: s["tool"], "CAVA detected without starting a player")
            time.sleep(.15)
            eager_config = (home / "test-cava-config/cava.ini").exists()
            call("playback", "true")
            display.until(state, lambda s: s["reader"] and s["frames"] > 4, "synthetic player and CAVA frames")
            initial = sample("silent")
            set_mode("192")
            display.until(state, lambda s: abs(s["levels"][0] - 192/255) < .001, "rising spectrum")
            time.sleep(.20)
            held = sample("steady")
            # A settled level must still recolor immediately on style/palette
            # change. No unrelated time tick should be needed to request paint.
            palette_start = state()["ticks"]
            for mode in ("glass", "material", "classic"):
                for light, expected in ((True, "#e35669"), (False, "#b22a34")):
                    before = state()["paints"]
                    call("palette", mode, str(light).lower())
                    display.until(state, lambda s: s["paints"] > before and s["red"] == expected,
                                  mode + ": stationary palette repaint")
            palette_ticks = state()["ticks"] - palette_start
            set_mode("moving")
            display.until(state, lambda s: max(s["levels"]) - min(s["levels"]) > .1, "spectrum resumed")
            moving = sample("changing")
            set_mode("0")
            display.until(state, lambda s: s["target"] == 0 and max(s["peaks"]) > .1,
                          "peaks continue to fall rather than snapping to zero")
            display.until(state, lambda s: max(s["peaks"]) < .001 and max(s["levels"]) < .001, "falling peaks")
            time.sleep(.20)
            quiet = sample("after_decay")
            call("playback", "false")
            display.until(state, lambda s: not s["reader"], "pause stops reader")
            stopped = sample("paused")
            set_mode("156")
            call("playback", "true")
            display.until(state, lambda s: s["reader"] and s["levels"][0] > .55, "resumed player")
            call("panel", "false")
            display.until(state, lambda s: not s["reader"], "hidden bar stops the audio reader")
            hidden = sample("hidden")
            call("panel", "true")
            display.until(state, lambda s: s["reader"] and s["levels"][0] > .55, "visible bar resumed")
            if os.getenv("FENESTRA_CAVA_METRICS") == "1":
                print("CAVA actual counters / approximate 0.8 s:", json.dumps(samples, sort_keys=True),
                      "startup config created:", eager_config, flush=True)
        self.assertFalse(eager_config, "opening a bar without a player must not start a CAVA config writer")
        for phase in (initial, held, quiet):
            self.assertGreater(phase["frames"], 5)
            self.assertEqual(phase["ticks"], 0, samples)
            self.assertEqual(phase["paints"], 0, samples)
        self.assertEqual(palette_ticks, 0, "palette changes do not restart audio animation")
        self.assertGreater(moving["ticks"], 5, samples)
        self.assertGreater(moving["paints"], 5, samples)
        self.assertGreaterEqual(moving["ticks"], moving["frames"] * .5, samples)
        self.assertGreaterEqual(moving["paints"], min(moving["frames"], moving["ticks"]) * .5, samples)
        for phase in (stopped, hidden):
            self.assertEqual(phase, {"ticks": 0, "frames": 0, "paints": 0}, samples)

    def test_resume_while_previous_reader_is_stopping(self):
        shell, home, call, state, set_mode = self.fixture()
        set_mode("192")
        with shell.shell_session():
            call("playback", "true")
            display.until(state, lambda s: s["reader"] and s["frames"] > 4, "started initial reader")
            for toggle in ("playback", "panel"):
                before = state()
                pid = before["pid"]
                self.assertGreater(pid, 0)
                # The child has received TERM but will not exit until the test
                # explicitly releases it. There must be no second user action.
                hold = home / "slow-exit"
                release = home / f"release-{pid}"
                hold.touch()
                try:
                    call(toggle, "false")
                    display.until((home / f"stopping-{pid}").exists, bool, f"{toggle}: received TERM")
                    call(toggle, "true")
                    waiting = display.until(state, lambda s: s["active"], f"{toggle}: requested again")
                    self.assertEqual(waiting["pid"], pid)
                finally:
                    release.touch()
                    hold.unlink(missing_ok=True)
                def recovered(s):
                    return (s["reader"] and s["pid"] > 0 and s["pid"] != pid
                            and s["frames"] > waiting["frames"] + 4 and s["levels"][0] > .55)
                display.until(state, recovered, f"{toggle}: replacement reader and new frames")

            # Unexpected termination (e.g. unavailable input backend) must
            # not spin up a new CAVA process every time it exits.
            starts = (home / "cava-starts").read_text().splitlines()
            self.assertEqual(len(starts), 3)
            (home / "ordinary-exit").touch()
            display.until(state, lambda s: not s["reader"], "ordinary exit")
            time.sleep(.4)
            self.assertFalse(state()["reader"])
            self.assertEqual((home / "cava-starts").read_text().splitlines(), starts)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
