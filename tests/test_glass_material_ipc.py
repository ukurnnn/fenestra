"""One contrast-bounded film per panel; no real desktop access or IPC required."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

from qml_fixture import stage_fixture


@unittest.skipUnless(shutil.which("qs"), "requires Quickshell")
class GlassMaterialTests(unittest.TestCase):
    def test_role_coverage_and_ink(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / "config"
            shell = shutil.copytree(Path(__file__).resolve().parents[1] / "shell", config / "quickshell")
            ui = json.loads((shell / "ui-style.default.json").read_text())
            ui.update(uiStyle="glass", sheenEnabled=False)
            (shell / "ui-style.json").write_text(json.dumps(ui))
            entry = stage_fixture(shell, "glass-material.qml")
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config), XDG_RUNTIME_DIR=tmp,
                       XDG_CACHE_HOME=str(home / "cache"), XDG_STATE_HOME=str(home / "state"),
                       XDG_DATA_HOME=str(home / "data"), QT_QPA_PLATFORM="offscreen",
                       QT_QUICK_BACKEND="software", QT_SCALE_FACTOR="1", FENESTRA_NIRI_GLASS="0",
                       DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/no-system-bus")
            for key in ("NIRI_SOCKET", "WAYLAND_DISPLAY", "DISPLAY", "DBUS_SESSION_BUS_ADDRESS"):
                env.pop(key, None)
            proc = subprocess.run(["qs", "-p", str(entry)], env=env, cwd=home, stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, text=True, timeout=20)
            self.assertEqual(proc.returncode, 0, proc.stdout)
            self.assertNotRegex(proc.stdout, r"TypeError|ReferenceError|Binding loop")
            self.assertIn("GLASS_ROLE_OK", proc.stdout)
            self.assertEqual(re.findall(r"GLASS_ROLE (\d+) true", proc.stdout),
                             [str(i) for i in range(54)], proc.stdout)
