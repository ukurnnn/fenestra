"""Exercise motion in a disposable shell, including interrupted page changes."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


@unittest.skipUnless(shutil.which("qs"), "requires Quickshell")
class MaterialMotionTest(unittest.TestCase):
    def test_motion_scope(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / ".config"
            shell = shutil.copytree(Path(__file__).resolve().parents[1] / "shell",
                                    config / "quickshell")
            script = shell / "motion.qml"
            script.write_text("""
import QtQuick
import Quickshell
import "."
import "./controlcenter"

ShellRoot {
    Item {
        id: host
        property string currentPage: "a"
        property var loadedPages: ({})
        width: 400
        height: 240
        CCPageLoader { id: page; controller: host; pageId: "b"; pageUrl: "" }
        Rectangle {
            id: surface
            width: 100; height: 60; radius: 16
            MouseArea { id: input; anchors.fill: parent }
            MaterialPress { id: wave; surface: surface; input: input; ink: "black" }
        }
        CCSwitch { id: toggle; width: 160 }
    }
    Timer {
        property int step: 0
        interval: 150
        running: true
        repeat: true
        onTriggered: {
            switch (step++) {
            case 0:
                Theme.uiStyle = "material"
                Theme.sheenEnabled = true
                host.currentPage = "b"
                toggle.checked = true
                console.log("ENTER", wave.item !== null, page.opacity === 0, page.scale < 1)
                break
            case 1:
                host.currentPage = "a"
                host.currentPage = "b"
                interval = 520
                break
            case 2:
                console.log("SETTLED", page.opacity, page.scale, page.enabled)
                Theme.sheenEnabled = false
                host.currentPage = "a"
                console.log("REDUCED", wave.active, page.opacity, page.scale)
                Theme.sheenEnabled = true
                for (const style of ["classic", "glass"]) {
                    Theme.uiStyle = style
                    console.log("OTHER", style, wave.active, Theme.materialMotion, page.scale)
                }
                Qt.quit()
            }
        }
    }
}
""")
            result = subprocess.run(["qs", "-p", str(script)], cwd=home, timeout=10,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                    env=dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config),
                                             XDG_RUNTIME_DIR=tmp, XDG_DATA_HOME=str(home / "data"),
                                             XDG_CACHE_HOME=str(home / "cache"),
                                             XDG_STATE_HOME=str(home / "state"),
                                             QT_QPA_PLATFORM="offscreen"))
            self.assertEqual(result.returncode, 0, result.stdout)
            for marker in ("ENTER true true true", "SETTLED 1 1 true", "REDUCED false 0 1",
                           "OTHER classic false false 1", "OTHER glass false false 1"):
                self.assertIn(marker, result.stdout)
            self.assertNotRegex(result.stdout, r"TypeError|ReferenceError|Binding loop|Cannot set a duration")
