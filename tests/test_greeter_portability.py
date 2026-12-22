"""Public session-discovery CLI and login host selection, without a real login."""
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

GREETER = Path(__file__).resolve().parents[1] / "greeter"


class GreeterPortability(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.data = self.root / "data"
        self.entries = self.data / "wayland-sessions"
        self.entries.mkdir(parents=True)
        self.env = dict(PATH=str(self.bin), HOME=str(self.root), TMPDIR=str(self.root),
                        XDG_DATA_DIRS=str(self.data), GREETD_SOCK=str(self.root / "unused"))
        self.env["HOST_LOG"] = str(self.root / "host")

    def executable(self, name, body="exit 0"):
        path = self.bin / name
        path.write_text("#!/bin/sh\n" + body + "\n")
        path.chmod(0o755)
        return path

    def sessions(self):
        return json.loads(subprocess.check_output([sys.executable, "-B", GREETER / "sessions.py"],
                                                  env=self.env, text=True))

    def entry(self, filename, content):
        path = self.entries / (filename + ".desktop")
        path.write_text("[Desktop Entry]\nType=Application\n" + content + "\n")
        return path

    def test_desktop_entries_preserve_argv_and_session_identity(self):
        app = self.executable("compositor")
        self.executable("uwsm")
        path = self.entry("hyprland-uwsm", 'Name=Hyprland (managed)\nDesktopNames=Hyprland;WM;\n'
                          'TryExec=uwsm\nExec=uwsm start -e -D Hyprland "one argument" %% %c %k %F')
        self.entry("niri", f"Name=Niri\nExec={app}\nDesktopNames=niri")
        hypr, niri = self.sessions()
        self.assertEqual(hypr, dict(id="hyprland-uwsm", name="Hyprland (managed)",
                         argv=["uwsm", "start", "-e", "-D", "Hyprland", "one argument",
                               "%", "Hyprland (managed)", str(path)], desktop="Hyprland:WM"))
        self.assertEqual(niri["argv"], [str(app)])
        self.assertEqual(niri["desktop"], "niri")

    def test_empty_missing_invalid_or_hidden_do_not_invent_niri(self):
        self.executable("wm")
        other = self.root / "second" / "wayland-sessions"
        other.mkdir(parents=True)
        (other / "duplicate.desktop").write_text("[Desktop Entry]\nType=Application\nName=WM\nExec=wm\n")
        self.env["XDG_DATA_DIRS"] += ":" + str(other.parent)
        self.entry("duplicate", "Name=mask\nExec=wm\nHidden=true")
        self.entry("broken", "Name=Missing\nExec=not-on-path")
        self.entry("relative", "Name=Relative to greeter\nExec=./wm")
        self.entry("no-wrapper", "Name=Missing TryExec\nExec=wm\nTryExec=absent")
        self.entry("unclosed", 'Name=Quotes\nExec=wm "unterminated')
        self.assertEqual(self.sessions(), [])

    def host(self, host=None):
        for cmd in ("bash", "cat", "mktemp", "rm"):
            dest = self.bin / cmd
            if not dest.exists():
                dest.symlink_to(shutil.which(cmd))
        self.executable("qs")
        (self.bin / "python3").touch(mode=0o755)
        env = self.env.copy()
        if host is not None:
            env["GREETER_COMPOSITOR"] = host
        return subprocess.run(["bash", GREETER / "launch.sh"], env=env, text=True, capture_output=True)

    def test_auto_prefers_existing_niri_and_removes_private_configuration(self):
        self.executable("niri", 'printf "%s\\n" "$2" > "$HOST_LOG.path"; cat "$2" > "$HOST_LOG"')
        self.executable("Hyprland", "exit 5")
        proc = self.host()
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("spawn-at-startup", Path(self.env["HOST_LOG"]).read_text())
        self.assertFalse(Path(Path(self.env["HOST_LOG"] + ".path").read_text().strip()).exists())

    def test_hyprland_only_host_and_explicit_missing_host(self):
        self.executable("Hyprland")
        self.executable("hyprctl")
        self.executable("start-hyprland", 'test "$1" = -- && test "$2" = -c && cat "$3" > "$HOST_LOG"')
        proc = self.host()
        self.assertEqual(proc.returncode, 0, proc.stderr)
        config = Path(self.env["HOST_LOG"]).read_text()
        self.assertIn('hl.on("hyprland.start"', config)
        self.assertIn("qs -p /etc/xdg/quickshell/greeter/shell.qml", config)
        self.assertIn("hl.dsp.exit()", config)
        self.assertNotIn("niri ", config)
        self.assertNotEqual(self.host("niri").returncode, 0)
        self.assertNotEqual(self.host("bogus").returncode, 0)


if __name__ == "__main__":
    unittest.main()
