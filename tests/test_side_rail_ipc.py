"""Measure the genuinely vertical rail in an isolated offscreen window."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

from qml_fixture import niri_fixture, stage_fixture

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("qs"), "requires Quickshell")
class SideRailTests(unittest.TestCase):
    def test_vertical_status_matrix(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            shell = shutil.copytree(ROOT / "shell", home / "config/quickshell")
            script = stage_fixture(shell, "side-rail.qml")
            env = dict(os.environ, HOME=tmp, XDG_RUNTIME_DIR=tmp, XDG_CONFIG_HOME=str(home / "config"),
                       XDG_CACHE_HOME=str(home / "cache"), XDG_STATE_HOME=str(home / "state"),
                       XDG_DATA_HOME=str(home / "data"), QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                       QT_SCALE_FACTOR="1", FENESTRA_NIRI_GLASS="0", DBUS_SESSION_BUS_ADDRESS="unix:path=" + tmp + "/no-bus",
                       DBUS_SYSTEM_BUS_ADDRESS="unix:path=" + tmp + "/no-system-bus")
            for key in ("NIRI_SOCKET", "WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE",
                        "QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"):
                env.pop(key, None)
            niri_fixture(env, home)
            result = subprocess.run(["qs", "-p", str(script)], env=env, cwd=home, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True, timeout=40)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertNotRegex(result.stdout, r"SIDE_RAIL_FAIL|TypeError|ReferenceError|Cannot assign|Binding loop")
            self.assertCountEqual(re.findall(r"SIDE_RAIL_OK (\d+)", result.stdout), [str(i) for i in range(96)], result.stdout)
            self.assertIn("SIDE_RAIL_OVERFLOW_OK", result.stdout)
            self.assertIn("SIDE_RAIL_FALLBACK_OK", result.stdout)
            frames = re.findall(r"SIDE_RAIL_FRAME ([\w-]+-\d+)", result.stdout)
            expected = [f"sidebar-{edge}-islands-{family}-{scale}"
                        for edge in ("left", "right") for family in ("classic", "glass", "material")
                        for scale in (100, 150)]
            expected += [f"sidebar-{edge}-dynamic-material-100" for edge in ("left", "right")]
            self.assertCountEqual(frames, expected, result.stdout)
            for name in frames:
                frame = home / (name + ".png")
                self.assertGreater(frame.stat().st_size, 100)
                output = os.getenv("FENESTRA_TEST_SIDE_RAIL_FRAMES") or os.getenv("FENESTRA_TEST_STUDIO_FRAMES")
                if output:
                    Path(output).mkdir(parents=True, exist_ok=True)
                    shutil.copy2(frame, output)
