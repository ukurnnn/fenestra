"""Exercise the actual launcher with synthetic windows and an explicitly isolated Wayland session."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from qml_fixture import stage_fixture


@unittest.skipUnless(shutil.which("qs") and os.getenv("FENESTRA_TEST_IPC") == "1"
                     and os.getenv("WAYLAND_DISPLAY") and os.getenv("XDG_RUNTIME_DIR"),
                     "requires Quickshell and an explicitly isolated Wayland compositor")
class LauncherRoadmapTest(unittest.TestCase):
    def test_quickshell_entry_point(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            shell = shutil.copytree(Path(__file__).resolve().parents[1] / "shell", home / "config/quickshell")
            script = stage_fixture(shell, "launcher-roadmap.qml")
            bindir = home / "bin"
            bindir.mkdir()
            # Even a failing test cannot contact the user's compositor, see their
            # clipboard, launch real applications, or run the real package manager.
            for cmd in ("niri", "cliphist", "wl-copy", "wl-paste", "bash", "sh", "xdg-open"):
                mock = bindir / cmd
                mock.write_text("#!/bin/sh\nexit 1\n")
                mock.chmod(0o700)
            # Stand-in file search: the first result deliberately finishes after
            # the launcher has received another query. No actual home is scanned.
            (bindir / "sh").write_text(
                "#!/bin/sh\ncase \"$4\" in old-query) /bin/sleep .45; printf '/fixture/old result\\0';; "
                "new-query) printf '/fixture/new result\\0';; *) exit 1;; esac\n")
            # Start with a genuinely empty, watched application directory, not host .desktop files.
            (home / "data/applications").mkdir(parents=True)
            (home / "empty-share").mkdir()
            display = str(Path(os.environ["XDG_RUNTIME_DIR"]) / os.environ["WAYLAND_DISPLAY"])
            env = dict(HOME=tmp, PATH=str(bindir), LANG="C.UTF-8", XDG_CONFIG_HOME=str(home / "config"),
                       XDG_CACHE_HOME=str(home / "cache"), XDG_STATE_HOME=str(home / "state"),
                       XDG_DATA_HOME=str(home / "data"), XDG_DATA_DIRS=str(home / "empty-share"),
                       XDG_RUNTIME_DIR=tmp, QT_QPA_PLATFORM="wayland", QT_QUICK_BACKEND="software",
                       XDG_CURRENT_DESKTOP="niri", WAYLAND_DISPLAY=display, NIRI_SOCKET=tmp+"/absent",
                       DBUS_SESSION_BUS_ADDRESS="unix:path="+tmp+"/absent", NO_COLOR="1")
            result = subprocess.run([shutil.which("qs"), "-p", str(script)], env=env, cwd=home, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True, timeout=15)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertNotIn("LAUNCHER_CHECK_FAILED", result.stdout)
            self.assertNotIn("TypeError", result.stdout)
            self.assertIn("LAUNCHER_CHECKS 23", result.stdout)




# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()

if __name__ == "__main__":
    unittest.main()
