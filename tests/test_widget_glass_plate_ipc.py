"""Measure the shared desktop glass plate with real offscreen Qt rendering."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

from qml_fixture import stage_fixture

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("qs"), "requires Quickshell")
class WidgetGlassPlateTests(unittest.TestCase):
    def test_dark_light_coverage_and_rendered_plate(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            shell = shutil.copytree(ROOT / "shell", home / "config/quickshell")
            script = stage_fixture(shell, "widget-glass-plate.qml")
            env = dict(os.environ, HOME=tmp, XDG_RUNTIME_DIR=tmp, XDG_CONFIG_HOME=str(home / "config"),
                       XDG_CACHE_HOME=str(home / "cache"), XDG_STATE_HOME=str(home / "state"),
                       XDG_DATA_HOME=str(home / "data"), QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                       QT_SCALE_FACTOR="1", FENESTRA_NIRI_GLASS="0", DBUS_SESSION_BUS_ADDRESS="unix:path=" + tmp + "/no-bus",
                       DBUS_SYSTEM_BUS_ADDRESS="unix:path=" + tmp + "/no-system-bus")
            for key in ("NIRI_SOCKET", "WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE",
                        "QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"):
                env.pop(key, None)
            result = subprocess.run(["qs", "-p", str(script)], env=env, cwd=home, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True, timeout=30)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertNotRegex(result.stdout, r"WIDGET_GLASS_FAIL|TypeError|ReferenceError|Cannot assign|Binding loop")
            frames = re.findall(r"WIDGET_GLASS_FRAME (\d+) (\{[^\n]+\})", result.stdout)
            self.assertCountEqual([int(f) for f, _ in frames], range(6), result.stdout)
            for index, raw in frames:
                path = home / f"widget-glass-{index}.png"
                self.assertGreater(path.stat().st_size, 100)
                # The fixture probes both extremes in QML even on CI without
                # Pillow. Where present, additionally measure the real centre
                # film rendered onto each swatch, away from the sample text.
                try:
                    from PIL import Image
                except ImportError:
                    continue
                actual = Image.open(path).convert("RGB")
                expected = json.loads(raw)
                for x, key in ((72, "dark"), (292, "light")):
                    rgb = tuple(bytes.fromhex(expected[key].lstrip("#"))[-3:])
                    measured = actual.getpixel((x, 65))
                    self.assertTrue(all(abs(a-b) <= 3 for a, b in zip(rgb, measured)),
                                    (index, key, rgb, measured))
