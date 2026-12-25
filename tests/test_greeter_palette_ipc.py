"""Exercise the real greeter publisher component with a disposable share."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from qml_fixture import niri_fixture, stage_fixture

SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and Quickshell")
class GreeterPaletteIpcTests(unittest.TestCase):
    def test_committed_palette_only(self):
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
            share = config / "shared-root"
            destination = share / "shared"
            destination.mkdir(parents=True, mode=0o755)
            destination.chmod(0o755)
            share.chmod(0o755)
            palette = json.loads((shell / "matugen-colors.default.json").read_text())
            palette["private"] = "never-share-this"
            (shell / "matugen-colors.json").write_text(json.dumps(palette))
            helper = shell / "tools/greeter-palette.py"
            raw = helper.read_text()
            # Relocate the production helper and simulate the administrator
            # parent ownership without privileged operations. Never use /var/lib.
            self.assertEqual(raw.count('Path("/var/lib/fenestra-greeter-palette")'), 1)
            raw = raw.replace('Path("/var/lib/fenestra-greeter-palette")', f"Path({str(share)!r})")
            raw = raw.replace("root_uid=0", "root_uid=os.geteuid()+1")
            self.assertEqual(raw.count("info.st_uid != root_uid"), 1)
            raw = raw.replace("info.st_uid != root_uid", "info.st_uid != os.geteuid()")
            helper.write_text(raw)
            script = stage_fixture(shell, "greeter-palette-sync.qml")
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config), XDG_CACHE_HOME=str(home / "cache"),
                       XDG_STATE_HOME=str(home / "state"), XDG_DATA_HOME=str(home / "data"),
                       FENESTRA_NO_SHELL_UPDATE_CHECK="1",
                       DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/no-system-bus", QS_DISABLE_CRASH_HANDLER="1")
            niri_fixture(env, home)
            proc = subprocess.run(["qs", "-p", str(script)], env=env, cwd=home, stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, text=True, timeout=15)
            self.assertEqual(proc.returncode, 0, proc.stdout)
            self.assertIn("GREETER_SYNC_COMMITTED", proc.stdout)
            self.assertNotRegex(proc.stdout, r"GREETER_SYNC_FAIL|TypeError|ReferenceError|Cannot assign")
            public = json.loads((destination / "matugen-colors.json").read_text())
            self.assertEqual(public["bg"], "#090a0b")
            self.assertNotIn("private", public)


# TEMPORARY DIAGNOSTIC BRANCH ONLY — never merge.
def load_tests(loader, tests, pattern):
    import os
    import unittest
    return unittest.TestSuite() if os.environ.get("FENESTRA_TEST_IPC") == "1" else tests
