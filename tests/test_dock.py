"""Exercise the actual layer surface in a disposable Wayland session."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland")
class DockTest(unittest.TestCase):
    def test_visibility_and_window_events(self):
        with tempfile.TemporaryDirectory() as tmp:
            config = Path(tmp) / "config"
            shell = shutil.copytree(Path(__file__).resolve().parents[1] / "shell",
                                    config / "quickshell")
            script = shell / "dock-test.qml"
            script.write_text("""
import QtQuick
import Quickshell
import "."

ShellRoot {
    Dock { id: dock }
    Timer {
        interval: 350
        running: true
        repeat: true
        property int step: 0
        onTriggered: {
            if (step === 0) {
                DockConfig.pinnedApps = []
                DockConfig.enabled = true
            } else if (step === 1) {
                console.log("EMPTY", dock.visible, dock.dockW > 0)
                DockConfig.resolvedPins = [{id: "kitty.desktop", icon: "kitty"}]
                DockConfig.enabled = false
            } else if (step === 2) {
                console.log("DISABLED", dock.visible)
                DockConfig.enabled = true
                DockConfig.position = "right"
            } else {
                NiriService.windows = [{id: 42, app_id: "Kitty"}]
                console.log("RUNNING", dock.visible, dock.vertical, !!dock.runningIds["kitty.desktop"])
                NiriService.windows = []
                console.log("CLOSED", !!dock.runningIds["kitty.desktop"])
                Qt.quit()
            }
            step++
        }
    }
}
""")
            result = subprocess.run(["qs", "-p", str(script)], cwd=tmp, timeout=10,
                                    env=dict(os.environ, XDG_CONFIG_HOME=str(config)),
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            self.assertEqual(result.returncode, 0, result.stdout)
            for marker in ("EMPTY true true", "DISABLED false", "RUNNING true true true", "CLOSED false"):
                self.assertIn(marker, result.stdout)
            self.assertNotRegex(result.stdout, r"TypeError|ReferenceError|Binding loop")
