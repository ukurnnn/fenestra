"""Exercise the controls with a private offscreen Qt window, never the desktop."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from qml_fixture import stage_fixture


@unittest.skipUnless(shutil.which("qs"), "requires Quickshell")
class MaterialMotionTest(unittest.TestCase):
    def run_fixture(self, name):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / ".config"
            shell = shutil.copytree(Path(__file__).resolve().parents[1] / "shell",
                                    config / "quickshell")
            shutil.copyfile(shell / "ui-style.default.json", shell / "ui-style.json")
            (shell / "SamplePage.qml").write_text("import QtQuick\nItem { required property var cc }\n")
            script = stage_fixture(shell, name)
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config), XDG_RUNTIME_DIR=tmp,
                       XDG_DATA_HOME=str(home / "data"), XDG_CACHE_HOME=str(home / "cache"),
                       XDG_STATE_HOME=str(home / "state"), QT_QPA_PLATFORM="offscreen",
                       QT_QUICK_BACKEND="software")
            for key in ("NIRI_SOCKET", "WAYLAND_DISPLAY", "DISPLAY", "DBUS_SESSION_BUS_ADDRESS"):
                env.pop(key, None)
            return subprocess.run(["qs", "-p", str(script)], cwd=home, timeout=12, env=env,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)

    def test_motion_scope(self):
        result = self.run_fixture("control-motion.qml")
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertNotRegex(result.stdout, r"MOTION_FAIL|TypeError|ReferenceError|Binding loop|Cannot set a duration")
        self.assertIn("MOTION_OK", result.stdout)

    def test_edge_activation(self):
        result = self.run_fixture("control-pointer.qml")
        if 'module "QtTest" is not installed' in result.stdout:
            self.skipTest("requires the QtTest QML module for synthetic pointer events")
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertNotRegex(result.stdout, r"POINTER_FAIL|TypeError|ReferenceError|Binding loop")
        self.assertIn("POINTER_OK", result.stdout)
