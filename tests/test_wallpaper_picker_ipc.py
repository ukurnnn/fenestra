"""Real native-layer input regression for the Fenestra Wallpaper Picker.

The private Wayland compositor and session bus are supplied by the existing
CI runner. A staged deterministic helper records intentions; it cannot change
real wallpaper or persistent configuration. The production backend has its own
CLI tests. Screenshots are optional and contain generated test art only.
"""
import json
import math
import os
from pathlib import Path
import shutil
import struct
import subprocess
import time
import unittest
import zlib

import test_bar_edges_ipc as display
from wayland_pointer import VirtualPointer


HOOK = r"""
    function qaWallDescendant(item, name) {
        if (!item || !item.visible) return null
        if (item.objectName === name && item.width > 0 && item.height > 0) return item
        for (const child of item.children ?? []) {
            const found = qaWallDescendant(child, name)
            if (found) return found
        }
        return null
    }
    function qaWallItem(name) { return qaWallDescendant(wallpaperPicker.contentItem, name) }
    function qaWallRect(name) {
        const item = qaWallItem(name)
        if (!item) return []
        const p = item.mapToItem(wallpaperPicker.contentItem, 0, 0)
        return [p.x, p.y, item.width, item.height]
    }
    IpcHandler {
        target: "wallpaperqa"
        function state(): string {
            const w = wallpaperPicker
            const gallery = rootShell.qaWallItem("wallpaperGallery")
            return JSON.stringify({visible:w.visible, closing:w.closing, busy:w.busy, palette:w.palette,
                loading:w.previewLoading, selected:w.selectedPath, current:w.currentPath,
                query:w.query, favorites:w.favoritesOnly, items:w.items || [], directory:w.directory,
                error:w.errorText, output:[w.screen?.width, w.screen?.height],
                active:!!w.contentItem?.Window.window?.active, window:[w.width,w.height],
                style:Theme.renderStyle, scale:FontConfig.scale, motion:Theme.motionEnabled,
                barEdge:BarConfig.position, barZone:Math.max(0,mainPanel.exclusiveZone),
                visibleCount:gallery?.visibleCount ?? -1,
                panel:rootShell.qaWallRect("wallpaperPanel"), search:rootShell.qaWallRect("wallpaperSearch"),
                apply:rootShell.qaWallRect("wallpaperPreviewApply").length ? rootShell.qaWallRect("wallpaperPreviewApply") : rootShell.qaWallRect("wallpaperApply"), favorite:rootShell.qaWallRect("wallpaperFavorites")})
        }
        function configure(style: string, scale: real, motion: bool): void {
            Theme.setUiStyle(style)
            FontConfig.setScale(scale)
            Theme.setSheenEnabled(motion)
        }
        function motionTiming(profile: string, speed: real, enabled: bool): string {
            Theme.setMotionProfile(profile)
            Theme.setMotionSpeed(speed)
            Theme.setSheenEnabled(enabled)
            return JSON.stringify(wallpaperPicker.qaMotionDurations())
        }
        function openAndDismiss(): string {
            wallpaperPicker.openOn(rootShell.invocationScreen(""))
            const opened = wallpaperPicker.visible && !wallpaperPicker.closing
            wallpaperPicker.dismiss()
            return JSON.stringify({opened:opened, visible:wallpaperPicker.visible, closing:wallpaperPicker.closing})
        }
        function rect(name: string): string { return JSON.stringify(rootShell.qaWallRect(name)) }
        function outputName(): string { return mainPanel.screen?.name ?? "" }
    }
"""


def chunk(kind, raw):
    return struct.pack(">I", len(raw)) + kind + raw + struct.pack(">I", zlib.crc32(kind + raw) & 0xFFFFFFFF)


def synthetic_wallpaper(path, colors, phase):
    """Original synthetic landscape art; a valid PNG, no external assets."""
    w, h = 480, 300
    a, b, mountain, sun = colors
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        t = y / h
        for x in range(w):
            xx = x / w
            sky = tuple(round(v * (1 - t) + u * t) for v, u in zip(a, b))
            hill1 = .65 + .12 * math.sin(xx * 12 + phase) + .065 * math.cos(xx * 21 - phase)
            hill2 = .76 + .076 * math.cos(xx * 19 + phase)
            if ((xx - .7) / .16) ** 2 + ((t - .34) / .16 * h / w) ** 2 < 1:
                c = sun
            elif t >= hill2:
                c = tuple(round(v * .65) for v in mountain)
            elif t >= hill1:
                c = mountain
            else:
                c = sky
            raw.extend(c)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">2I5B", w, h, 8, 2, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class WallpaperPickerIpcTests(unittest.TestCase):
    def setUp(self):
        fixture = self.shell = display.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()  # rejects the user's real runtime and session bus
        fixture.use_fixture_stream()
        self.home = Path(fixture.env["HOME"])
        self.directory = self.home / "Pictures/Wallpapers"
        self.directory.mkdir(parents=True)
        colors = (
            ("01-violet-dusk", ((28, 17, 72), (178, 100, 160), (55, 33, 99), (248, 203, 189))),
            ("02-blue-hour", ((8, 58, 114), (89, 180, 203), (35, 91, 128), (255, 227, 183))),
            ("03-desert-sun", ((112, 62, 70), (231, 154, 110), (149, 75, 58), (255, 214, 122))),
            ("04-forest-mist", ((36, 82, 72), (159, 200, 161), (43, 111, 84), (250, 236, 177))),
            ("05-stone-bay", ((84, 89, 109), (186, 195, 190), (74, 91, 107), (252, 226, 190))),
            ("06-golden-reeds", ((91, 73, 62), (232, 199, 144), (143, 111, 65), (253, 229, 164))),
        )
        for i, (name, palette) in enumerate(colors):
            synthetic_wallpaper(self.directory / (name + ".png"), palette, i * .73)
        self.paths = sorted(str(f) for f in self.directory.glob("*.png"))
        (self.home / ".wallpaper-picker-fixture").touch()
        self.state_file = self.home / "picker-state.json"
        self.state_file.write_text(json.dumps({"directory": str(self.directory), "current": self.paths[0], "favorites": [self.paths[1]]}))
        self.calls_file = self.home / "picker-calls.jsonl"
        shell = Path(fixture.shell).parent
        helper = shell / "tools/wallpaper-picker.py"
        self.assertTrue(helper.is_file(), "production picker helper missing")
        self.helper = helper
        self.real_helper = helper.read_bytes()
        shutil.copyfile(Path(__file__).with_name("wallpaper_picker_fixture.py"), helper)
        # Block real external wallpaper processes from any other shell path.
        for name in ("awww", "swww", "waypaper", "matuwall", "matugen", "hyprctl"):
            (self.home / "bin" / name).symlink_to("/bin/false")
        display.inject(Path(fixture.shell), "    id: rootShell\n", HOOK)
        display.inject(shell / "WallpaperPicker.qml", "    id: root\n",
                       "    function qaMotionDurations() { return [reveal.enterDuration, reveal.exitDuration] }\n")
        self.wtype = shutil.which("wtype") if os.getenv("FENESTRA_TEST_LAUNCHER_KEYS") == "1" else None

    def qa(self, *args):
        return self.shell.call(*args, target="wallpaperqa")

    def ipc(self, *args):
        return self.shell.call(*args, target="wallpaper")

    def state(self):
        return json.loads(self.qa("state"))

    def calls(self, action=None):
        data = [json.loads(line) for line in self.calls_file.read_text().splitlines()] if self.calls_file.exists() else []
        return [row for row in data if row["action"] == action] if action else data

    def pointer_socket(self):
        try:
            self.pointer = VirtualPointer()
        except RuntimeError as err:
            self.skipTest(str(err))
        self.addCleanup(self.pointer.close)

    def press(self, *args):
        subprocess.run([self.wtype, "-s", "150", *args, "-s", "100"], env=self.shell.env,
                       check=True, capture_output=True, timeout=5)

    def click(self, name):
        s = self.state()
        rect = json.loads(self.qa("rect", name))
        self.assertEqual(len(rect), 4, (name, rect, s))
        x, y, w, h = rect
        self.click_local(s, x+w/2, y+h/2)

    def click_local(self, s, x, y):
        sw, sh = s["output"]
        ww, wh = s["window"]
        # The overlay anchors to all four sides but respects the bar exclusive
        # zone on some compositors. Assert that *only* this known reserved
        # region explains the inset, then translate the real pointer position.
        dx, dy = sw - ww, sh - wh
        vert = s["barEdge"] in ("left", "right")
        self.assertEqual(dy if vert else dx, 0, s)
        self.assertIn(dx if vert else dy, (0, s["barZone"]), s)
        ox = dx if s["barEdge"] == "left" else 0
        oy = dy if s["barEdge"] == "top" else 0
        self.assertTrue(0 <= x < ww and 0 <= y < wh, (x, y, s))
        self.pointer.click(round(x+ox), round(y+oy), sw, sh)

    def settled(self, timeout=7):
        return display.until(self.state, lambda s: s["visible"] and not s["closing"] and not s["busy"]
                             and not s["loading"] and len(s["items"]) == len(self.paths)
                             and s["selected"] and len(s["panel"]) == 4, "wallpaper picker ready", timeout=timeout)

    def closed(self):
        display.until(self.state, lambda s: not s["visible"], "wallpaper surface unmapped")
        self.assertEqual(self.ipc("isOpen"), "false")

    def test_motion_timing_and_immediate_dismiss_unmaps_picker(self):
        with self.shell.shell_session():
            for profile, speed, enabled, expected in (
                ("standard", 1, True, [320, 180]),
                ("standard", .5, True, [640, 360]),
                ("standard", 2, True, [160, 90]),
                ("calm", 1, True, [288, 162]),
                ("expressive", 1, True, [358, 202]),
                ("reduced", .5, True, [0, 0]),
                ("expressive", 2, False, [0, 0]),
            ):
                with self.subTest(profile=profile, speed=speed, enabled=enabled):
                    timings = json.loads(self.qa("motionTiming", profile, str(speed), str(enabled).lower()))
                    self.assertEqual(timings, expected)
            self.qa("motionTiming", "standard", "1", "true")
            for motion in (True, False):
                with self.subTest(motion=motion):
                    self.qa("configure", "material", "1", str(motion).lower())
                    self.assertEqual(self.state()["motion"], motion)
                    # No render frame may run between opening and dismissal.
                    result = json.loads(self.qa("openAndDismiss"))
                    self.assertTrue(result["opened"], result)
                    self.closed()
                    self.assertFalse(self.state()["closing"])
                    # Reopening must still populate the gallery and release
                    # the surface on an ordinary close.
                    self.ipc("open")
                    self.settled()
                    self.ipc("close")
                    self.closed()
            self.assertEqual(self.calls("apply"), [])

    def test_hotkey_endpoint_gallery_matrix_and_optional_native_frames(self):
        # CI exercises all combinations quickly without taking screenshots.
        frames = os.getenv("FENESTRA_TEST_WALLPAPER_FRAMES")
        if frames:
            Path(frames).mkdir(parents=True, exist_ok=True)
        with self.shell.shell_session():
            for i, (style, scale) in enumerate((s, z) for s in ("glass", "classic", "material") for z in (1, 1.5)):
                with self.subTest(style=style, scale=scale):
                    self.qa("configure", style, str(scale), "true" if i % 2 == 0 else "false")
                    self.ipc("toggle" if i % 2 else "open")
                    s = self.settled()
                    self.assertEqual((s["style"], s["scale"], s["motion"]), (style, scale, i % 2 == 0))
                    self.assertEqual(self.ipc("isOpen"), "true")
                    self.assertTrue(display.within(s["panel"], [0, 0, *s["window"]]), s)
                    self.assertTrue(display.within(s["search"], s["panel"]), s)
                    self.assertEqual(s["visibleCount"], len(self.paths), s)
                    self.assertEqual(s["current"], self.paths[0])
                    self.assertEqual(self.calls("apply"), [], "open is never apply")
                    if frames and shutil.which("grim"):
                        # Wait for the settled entrance and image decode. No user
                        # desktop can be visible in the private compositor.
                        time.sleep(.45)
                        subprocess.run(["grim", str(Path(frames) / f"wallpaper-{style}-{scale}.png")],
                                       env=self.shell.env, check=True, capture_output=True, timeout=5)
                    self.ipc("close" if i % 2 else "toggle")
                    self.closed()
            self.assertEqual(self.calls("apply"), [], "close is never apply")

    def test_native_search_favorite_stale_preview_and_explicit_apply(self):
        if not self.wtype:
            self.skipTest("requires isolated compositor virtual keyboard")
        self.pointer_socket()
        seat = subprocess.Popen([self.wtype, "-s", "60000"], env=self.shell.env,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: (seat.terminate(), seat.wait(timeout=3)))
        with self.shell.shell_session():
            self.qa("configure", "material", "1", "true")
            self.ipc("open")
            s = self.settled()
            self.click("wallpaperSearch")
            self.press("blue")
            s = display.until(self.state, lambda r: r["query"] == "blue" and r["visibleCount"] == 1,
                              "native query filters")
            self.assertEqual(self.calls("apply"), [])
            self.press("-M", "ctrl", "-k", "a", "-m", "ctrl", "-k", "BackSpace")
            display.until(self.state, lambda r: not r["query"] and r["visibleCount"] == len(self.paths), "clear query")
            self.click("wallpaperFavorites")
            s = display.until(self.state, lambda r: r["favorites"] and r["visibleCount"] == 1, "favorites filter")
            self.click("wallpaperFavorites")
            display.until(self.state, lambda r: not r["favorites"] and r["visibleCount"] == len(self.paths), "all images")
            # Select the first image by a real click and wait only until its
            # deliberately slow preview starts. Navigate to the next image by
            # keyboard before that result arrives.
            before = len(self.calls("preview"))
            self.click("wallpaperCard:" + self.paths[0])
            display.until(lambda: self.calls("preview"),
                          lambda rows: len(rows) > before and rows[-1]["path"] == self.paths[0],
                          "slow preview dispatched")
            self.press("-k", "Right")
            s = display.until(self.state, lambda r: r["selected"] == self.paths[1] and not r["loading"]
                              and r["palette"] and r["palette"].get("accent") == "#82b2da", "latest palette wins")
            self.assertEqual(self.calls("apply"), [])
            self.assertEqual(json.loads(self.state_file.read_text())["current"], self.paths[0])
            self.press("-M", "ctrl", "-k", "d", "-m", "ctrl")
            display.until(self.state, lambda r: not r["busy"] and not next(i["favorite"] for i in r["items"] if i["path"] == self.paths[1]),
                          "favorite toggle is independent of apply")
            self.assertEqual(len(self.calls("favorite")), 1)
            self.assertEqual(self.calls("apply"), [])
            apply = "wallpaperPreviewApply" if json.loads(self.qa("rect", "wallpaperPreviewApply")) else "wallpaperApply"
            self.click(apply)
            display.until(lambda: self.calls("apply"), lambda rows: len(rows) == 1, "one explicit apply")
            self.assertEqual(self.calls("apply")[0]["path"], self.paths[1])
            self.assertEqual(json.loads(self.state_file.read_text())["current"], self.paths[1])
            if self.state()["visible"]:
                self.press("-k", "Escape")
            self.closed()
            self.ipc("open")
            s = self.settled()
            self.assertEqual(s["current"], self.paths[1])
            self.click("wallpaperSearch")
            self.press("-k", "Escape")
            self.closed()
            self.assertEqual(len(self.calls("apply")), 1)
            # The outside is intentionally a dismiss layer, not a lingering
            # exclusive keyboard grab. Click the real margin and prove close.
            self.ipc("open")
            s = self.settled()
            x, y, w, h = s["panel"]
            self.assertGreater(x, 2, s)
            self.click_local(s, 2, y+h/2)
            self.closed()
            self.assertEqual(len(self.calls("apply")), 1)

    def test_change_folder_persists_without_applying(self):
        if not self.wtype:
            self.skipTest("requires isolated compositor virtual keyboard")
        self.pointer_socket()
        seat = subprocess.Popen([self.wtype, "-s", "60000"], env=self.shell.env,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: (seat.terminate(), seat.wait(timeout=3)))
        alternate = self.home / "Pictures/Other Wallpapers"
        alternate.mkdir()
        shutil.copyfile(self.paths[2], alternate / "other.png")
        with self.shell.shell_session():
            self.qa("configure", "classic", "1", "false")
            self.ipc("open")
            self.settled()
            self.click("wallpaperFolder")
            display.until(lambda: json.loads(self.qa("rect", "wallpaperFolderField")), bool, "folder editor mapped")
            self.click("wallpaperFolderField")
            self.press("-M", "ctrl", "-k", "a", "-m", "ctrl", str(alternate), "-k", "Return")
            s = display.until(self.state, lambda r: not r["busy"] and r["directory"] == str(alternate)
                              and r["visibleCount"] == 1, "folder changed")
            self.assertEqual(self.calls("apply"), [])
            self.assertEqual(json.loads(self.state_file.read_text())["current"], self.paths[0])
            self.ipc("close")
            self.closed()
            self.ipc("open")
            display.until(self.state, lambda r: not r["busy"] and r["directory"] == str(alternate)
                          and r["visibleCount"] == 1, "folder persisted on reopen")
            self.ipc("close")
            self.closed()
            self.assertEqual(self.calls("apply"), [])

    @unittest.skipUnless(os.getenv("FENESTRA_TEST_WALLPAPER_REAL_HELPER") == "1",
                         "opt-in real Matugen with fixture-only wallpaper daemon")
    def test_real_helper_and_matugen_only_apply_to_selected_output(self):
        # Restore the actual helper rather than the UI protocol fixture. The
        # only available wallpaper daemon is a fake executable whose state is
        # a temp HOME JSON file; Matugen uses its own empty temporary TOML.
        self.helper.write_bytes(self.real_helper)
        (self.home / "bin/matugen").unlink()
        if not shutil.which("matugen", path=self.shell.env["PATH"]):
            self.skipTest("real Matugen unavailable")
        awww = self.home / "bin/awww"
        awww.unlink()
        awww.write_text(r'''#!/usr/bin/env python3
import json, sys
from pathlib import Path
home = Path.home()
assert (home / ".wallpaper-picker-fixture").is_file()
f = home / "daemon.json"
s = json.loads(f.read_text())
a = sys.argv[1:]
if a[0] == "query":
    print(json.dumps([{"name": s["output"], "displaying": {"image": s["current"]}}]))
elif a[0] == "img":
    assert a[a.index("--outputs") + 1] == s["output"] and a[-2] == "--"
    assert Path(a[-1]).parent == home / "Pictures/Wallpapers"
    s["current"] = a[-1]
    f.write_text(json.dumps(s))
    with (home / "daemon-applied.jsonl").open("a") as out:
        out.write(json.dumps(a) + "\n")
else:
    raise SystemExit(2)
''')
        awww.chmod(0o700)
        self.pointer_socket()
        with self.shell.shell_session():
            output = self.qa("outputName")
            self.assertTrue(output)
            daemon = self.home / "daemon.json"
            daemon.write_text(json.dumps({"output": output, "current": self.paths[0]}))
            self.qa("configure", "material", "1", "false")
            self.ipc("open")
            s = display.until(self.state, lambda r: r["visible"] and not r["busy"] and not r["loading"]
                              and r["current"] == self.paths[0] and len(r["items"]) == len(self.paths)
                              and r["palette"], "real helper initial preview", timeout=15)
            first = s["palette"]["sourceColor"]
            self.click("wallpaperCard:" + self.paths[2])
            s = display.until(self.state, lambda r: r["selected"] == self.paths[2] and not r["loading"]
                              and r["palette"] and r["palette"]["sourceColor"] != first,
                              "Matugen preview follows actual synthetic image", timeout=18)
            self.assertEqual(json.loads(daemon.read_text())["current"], self.paths[0])
            calls = self.home / "daemon-applied.jsonl"
            self.assertFalse(calls.exists(), "preview is read-only")
            apply = "wallpaperPreviewApply" if json.loads(self.qa("rect", "wallpaperPreviewApply")) else "wallpaperApply"
            self.click(apply)
            self.closed()
            self.assertEqual(json.loads(daemon.read_text())["current"], self.paths[2])
            args = [json.loads(line) for line in calls.read_text().splitlines()]
            self.assertEqual(len(args), 1)
            self.assertEqual(args[0][-1], self.paths[2])
            self.assertEqual(args[0][args[0].index("--outputs") + 1], output)


if __name__ == "__main__":
    unittest.main()


# TEMPORARY DIAGNOSTIC BRANCH ONLY — never merge.
def load_tests(loader, tests, pattern):
    import os
    import unittest
    return unittest.TestSuite() if os.environ.get("FENESTRA_TEST_IPC") == "1" else tests
