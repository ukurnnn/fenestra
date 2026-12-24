"""Exercise the standard bar status chips on real Qt Quick in all styles."""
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
class BarStatusChipTests(unittest.TestCase):
    def test_chip_matrix(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            shell = shutil.copytree(ROOT / "shell", home / "config/quickshell")
            script = stage_fixture(shell, "bar-status-chips.qml")
            env = dict(os.environ, HOME=tmp, XDG_RUNTIME_DIR=tmp, XDG_CONFIG_HOME=str(home / "config"),
                       XDG_CACHE_HOME=str(home / "cache"), XDG_STATE_HOME=str(home / "state"),
                       XDG_DATA_HOME=str(home / "data"), QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                       QT_SCALE_FACTOR="1", FENESTRA_NIRI_GLASS="0", DBUS_SESSION_BUS_ADDRESS="unix:path=" + tmp + "/no-bus",
                       DBUS_SYSTEM_BUS_ADDRESS="unix:path=" + tmp + "/no-system-bus")
            for key in ("NIRI_SOCKET", "WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
                env.pop(key, None)
            result = subprocess.run(["qs", "-p", str(script)], env=env, cwd=home, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True, timeout=30)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertNotRegex(result.stdout, r"STATUS_CHIP_FAIL|TypeError|ReferenceError|Cannot assign|Binding loop")
            frames = re.findall(r"STATUS_CHIP_FRAME (\w+-\w+-\d+)", result.stdout)
            self.assertCountEqual(frames, [f"{s}-{p}-{z}" for s in ("glass", "classic", "material")
                                          for p in ("dark", "light") for z in (100, 150)], result.stdout)
            for frame in frames:
                self.assertGreater((home / (frame + ".png")).stat().st_size, 100)
            output = os.getenv("FENESTRA_TEST_STATUS_CHIP_FRAMES")
            if output:
                for frame in frames:
                    shutil.copy2(home / (frame + ".png"), output)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
