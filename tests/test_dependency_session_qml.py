"""Exercise the actual startup dependency probe with an isolated PATH and no compositor."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(shutil.which("qs"), "requires Quickshell")
class DependencySessionTests(unittest.TestCase):
    def test_only_a_niri_session_offers_to_install_niri(self):
        for backend, niri_on_path in (("niri", False), ("niri", True), ("hyprland", True), ("unknown", False)):
            with self.subTest(backend=backend, installed=niri_on_path), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                bin_dir = root / "bin"
                bin_dir.mkdir()
                (bin_dir / "bash").symlink_to(shutil.which("bash"))
                if niri_on_path:
                    (bin_dir / "niri").symlink_to(shutil.which("false"))
                shutil.copyfile(SHELL / "Dependencies.qml", root / "Dependencies.qml")
                types = {
                    "I18n": "function t(ru, en) { return en }",
                    "NotificationService": "function addNotification(n) {}",
                    "CompositorService": f'readonly property string compositorId: "{backend}"',
                }
                (root / "qmldir").write_text("".join(
                    f"singleton {name} 1.0 {name}.qml\n" for name in ["Dependencies", *types]))
                for name, body in types.items():
                    (root / (name + ".qml")).write_text(f"pragma Singleton\nimport QtQml\nQtObject {{ {body} }}")
                (root / "shell.qml").write_text('''import QtQuick
import Quickshell
import "."
ShellRoot {
    Timer {
        running: true; repeat: true; interval: 30
        onTriggered: {
            if (!Dependencies.ready) return
            const missing = Dependencies._missing.some(s => s.id === "niri")
            console.log("SESSION_PROBE", Dependencies.has("niri"), missing)
            Qt.quit()
        }
    }
}
''')
                run = subprocess.run([shutil.which("qs"), "-p", root / "shell.qml"], cwd=tmp,
                    env={"HOME": tmp, "XDG_RUNTIME_DIR": tmp, "XDG_CONFIG_HOME": tmp,
                         "XDG_CACHE_HOME": str(root / "cache"), "XDG_STATE_HOME": str(root / "state"),
                         "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                         "PATH": str(bin_dir), "LANG": "C.UTF-8"}, timeout=10,
                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
                self.assertEqual(run.returncode, 0, run.stdout)
                found = backend == "niri" and niri_on_path
                missing = backend == "niri" and not niri_on_path
                self.assertIn(f"SESSION_PROBE {str(found).lower()} {str(missing).lower()}", run.stdout)
