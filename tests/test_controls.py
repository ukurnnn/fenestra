"""Registry consistency and opt-in Qt Quick contrast checks."""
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
        offset = 3 * (int(y * h / 208) * w + int(x * w / 384))
        return data[offset:offset + 3]

    for x in (16, 200):
        for y in (16, 120):
            with test.subTest(image=image.name, x=x, y=y):
                ink = pixel(x + 14, y + 36)
                fill = pixel(x + 26, y + 36)
                dark, light = sorted(map(luminance, (ink, fill)))
                test.assertGreaterEqual((light + .05) / (dark + .05), 4.5, (ink, fill))
                if x == 16:
                    test.assertNotEqual(pixel(x + 1, y + 36), fill, "missing focus ring")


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
                                    text=True, timeout=60)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertEqual(result.stdout.count("CARD_OK"), 24, result.stdout)
            for style in ("glass", "material", "classic"):
                for language in ("ru", "en"):
                    for palette in ("light", "dark"):
                        for opacity in (50, 75):
                            check_card(self, home / f"{style}-{language}-{palette}-{opacity}.ppm")
