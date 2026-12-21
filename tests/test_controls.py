"""Registry consistency and opt-in Qt Quick contrast checks."""
from itertools import product
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest


SHELL = Path(__file__).resolve().parents[1] / "shell"


def luminance(rgb):
    def linear(channel):
        v = channel / 255
        return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4

    r, g, b = map(linear, rgb)
    return .2126 * r + .7152 * g + .0722 * b


def check_card(test, image):
    fmt, size, maximum, data = image.read_bytes().split(b"\n", 3)
    test.assertEqual((fmt, maximum), (b"P6", b"255"))
    w, h = map(int, size.split())

    def pixel(x, y):
        offset = 3 * (int(y * h / 448) * w + int(x * w / 568))
        return data[offset:offset + 3]

    for x, y in product((16, 200, 384), (16, 112, 240, 336)):
        with test.subTest(image=image.name, x=x, y=y):
            # Use the left padding, clear of tall Fira Code glyphs at 150%.
            fill = pixel(x + 5, y + 19)
            for sample in (11, 19):
                ink = pixel(x + sample, y + 11)
                dark, light = sorted(map(luminance, (ink, fill)))
                test.assertGreaterEqual((light + .05) / (dark + .05), 4.5, (ink, fill, sample))
            if x == 16 and y in (16, 240):
                test.assertNotEqual(pixel(x + 1, y + 44), fill, "missing focus ring")


class ControlTests(unittest.TestCase):
    def test_page_registry(self):
        source = (SHELL / "ControlCenter.qml").read_text()
        pages = re.findall(r'id: "(\w+)", file: "(\w+Page.qml)"', source)
        self.assertEqual(len(pages), len(dict(pages)))
        self.assertCountEqual([file for _, file in pages],
                              [p.name for p in (SHELL / "controlcenter").glob("CC*Page.qml")])
        for page in re.findall(r'(?:page|parentId): "(\w+)"', source):
            self.assertIn(page, dict(pages))

    @unittest.skipUnless(os.getenv("FENESTRA_TEST_GLASS") == "1", "requires Quickshell and Wayland")
    def test_tile_contrast(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / ".config"
            shell = shutil.copytree(SHELL, config / "quickshell")
            script = shell / "controls.qml"
            shutil.copyfile(Path(__file__).with_name("controls.qml"), script)
            style = json.loads((shell / "ui-style.default.json").read_text())
            style.update(sheenEnabled=False, uiStyle="glass")
            (shell / "ui-style.json").write_text(json.dumps(style))
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config),
                       XDG_CACHE_HOME=str(home / ".cache"), XDG_STATE_HOME=str(home / ".state"),
                       XDG_DATA_HOME=str(home / ".local/share"), FENESTRA_NIRI_GLASS="0")
            result = subprocess.run(["qs", "-p", str(script)], cwd=home, env=env,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    text=True, timeout=120)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertEqual(result.stdout.count("CARD_OK"), 72, result.stdout)
            frames = re.findall(r"FRAME #([0-9a-f]{6}) #([0-9a-f]{6}) #([0-9a-f]{6})", result.stdout)
            self.assertGreater(len({fill for fill, _, _ in frames}), 2, result.stdout)
            for fill, primary, secondary in frames:
                for ink in (primary, secondary):
                    dark, light = sorted(luminance(bytes.fromhex(c)) for c in (fill, ink))
                    self.assertGreaterEqual((light + .05) / (dark + .05), 4.5, (fill, ink))
            for case in product(("glass", "material", "classic"), ("ru", "en"),
                                ("light", "dark", "custom"), ("50", "75"), ("100", "150")):
                check_card(self, home / ("-".join(case) + ".ppm"))

    @unittest.skipUnless(os.getenv("FENESTRA_TEST_GLASS") == "1", "requires Quickshell and Wayland")
    def test_stats_without_thermal_sensor(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            script = home / "stats.qml"
            shutil.copyfile(Path(__file__).with_name("stats.qml"), script)
            source = (SHELL / "SystemStats.qml").read_text()
            (home / "SystemStats.qml").write_text(source.replace(
                "/sys/class/thermal/thermal_zone0/temp", str(home / "missing-sensor")))
            result = subprocess.run(["qs", "-p", str(script)], cwd=home, env=dict(os.environ, HOME=tmp),
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    text=True, timeout=15)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn("STATS_OK", result.stdout)
