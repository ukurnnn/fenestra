"""Exercise Settings → Colors → App themes and committed palette follow."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from qml_fixture import stage_fixture

SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and Quickshell")
class AppThemeSyncIpcTests(unittest.TestCase):
    def test_settings_preview_apply_follow_rollback(self):
        runtime = Path(os.environ.get("XDG_RUNTIME_DIR", "")).resolve()
        login = Path(f"/run/user/{os.getuid()}")
        display = Path(os.environ.get("WAYLAND_DISPLAY", "wayland-0"))
        bus = os.environ.get("DBUS_SESSION_BUS_ADDRESS", "")
        if runtime == login or (runtime / display).resolve().parent != runtime or not bus or f"{login}/bus" in bus:
            self.skipTest("isolated session required")
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / "config"
            shell = shutil.copytree(SHELL, config / "quickshell")
            (shell / "matugen-colors.json").write_bytes((shell / "matugen-colors.default.json").read_bytes())
            kitty = config / "kitty/kitty.conf"
            kitty.parent.mkdir()
            original = b"font_size 12\n# original configuration"
            kitty.write_bytes(original)
            script = stage_fixture(shell, "app-theme-sync.qml")
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config), XDG_CACHE_HOME=str(home / "cache"),
                       XDG_STATE_HOME=str(home / "state"), XDG_DATA_HOME=str(home / "data"), FENESTRA_NO_SHELL_UPDATE_CHECK="1",
                       DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/no-system-bus", QS_DISABLE_CRASH_HANDLER="1")
            result = subprocess.run(["qs", "-p", str(script)], env=env, cwd=home, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True, timeout=30)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertNotRegex(result.stdout, r"APP_THEME_FAIL|TypeError|ReferenceError|Cannot assign")
            for marker in ("APP_THEME_APPLIED", "APP_THEME_FOLLOWED", "APP_THEME_ROLLED_BACK"):
                self.assertIn(marker, result.stdout)
            self.assertEqual(kitty.read_bytes(), original)
            self.assertFalse((kitty.parent / "fenestra-colors.conf").exists())


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
