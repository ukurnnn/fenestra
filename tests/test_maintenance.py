"""Exercise deployment against disposable copies and linked checkouts."""
from contextlib import redirect_stdout
import importlib.util
import io
import json
import os
import runpy
import socket
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "maintenance", Path(__file__).resolve().parents[1] / "shell/tools/maintenance.py")
maintenance = importlib.util.module_from_spec(spec)
spec.loader.exec_module(maintenance)


class MaintenanceTests(unittest.TestCase):
    def test_roundtrip(self):
        for linked in (False, True):
            with self.subTest(linked=linked), tempfile.TemporaryDirectory() as tmp:
                directory = Path(tmp)
                target = directory / "quickshell"
                old = directory / "checkout" if linked else target
                old.mkdir()
                if linked:
                    target.symlink_to(old)
                (old / "shell.qml").write_text("previous")
                (old / "BarConfig.qml").touch()
                (old / "language.json").write_text('{"language":"ru"}')
                old_release = '{"tag":"v0.1.0","revision":"old"}\n'
                (old / "release-version.json").write_text(old_release)
                widget = '{"configVersion":6,"clockPosition":"custom","clockX":0.371}'
                (old / "widget-config.json").write_text(widget)
                (old / "profiles").mkdir()
                (old / "profiles/work.json").write_text("{}")
                with patch.object(maintenance, "exchange", side_effect=OSError):
                    with self.assertRaises(OSError):
                        maintenance.update(target)
                self.assertEqual((target / "shell.qml").read_text(), "previous")
                self.assertEqual((target / "release-version.json").read_text(), old_release)
                slot = maintenance.update(target)
                self.assertEqual((target / "profiles/work.json").read_text(), "{}")
                self.assertEqual((target / "language.json").read_text(), '{"language":"ru"}')
                self.assertEqual((target / "widget-config.json").read_text(), widget)
                self.assertEqual((target / "release-version.json").read_bytes(),
                                 (maintenance.SOURCE / "release-version.json").read_bytes())
                self.assertFalse(target.is_symlink())
                maintenance.rollback(target, slot)
                self.assertEqual(target.is_symlink(), linked)
                self.assertEqual((target / "shell.qml").read_text(), "previous")
                self.assertEqual((target / "release-version.json").read_text(), old_release)


class DoctorTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.target = self.root / "quickshell"
        self.target.mkdir()
        (self.target / "shell.qml").touch()
        (self.target / "BarConfig.qml").touch()
        (self.target / "release-version.json").write_text('{"tag":"v0.4.1"}')
        (self.target / ".fenestra-revision").write_text("a" * 40)
        self.command = self.root / "fenestra"
        self.command.symlink_to(maintenance.SOURCE.parent / "fenestra")
        self.env = dict(HOME=tmp.name, XDG_CONFIG_HOME=tmp.name, XDG_RUNTIME_DIR=tmp.name,
                        WAYLAND_DISPLAY="private-display", XDG_STATE_HOME=tmp.name,
                        DBUS_SESSION_BUS_ADDRESS="private-bus")
        for name in ("qs", "python3", "git", "niri"):
            command = self.root / name
            command.touch(mode=0o755)
        self.env["PATH"] = tmp.name

    def bind(self, path):
        path.parent.mkdir(parents=True, exist_ok=True)
        sock = socket.socket(socket.AF_UNIX)
        self.addCleanup(sock.close)
        sock.bind(str(path))

    def doctor(self, expected, *args):
        output = io.StringIO()
        with patch.dict(os.environ, self.env, clear=True), \
             patch.object(sys, "path", [str(maintenance.SOURCE / "tools"), *sys.path]), \
             patch.object(sys, "dont_write_bytecode", True), \
             patch.object(sys, "argv", [str(self.command), "doctor", *args]), \
             patch("health.PROC", self.root / "proc"), patch("health.PACMAN_DB", self.root), \
             patch("lock_pam.service_state", return_value="missing"), \
             patch("health.shutil.which", side_effect=lambda name: self.env["PATH"] if not os.path.isabs(name)
                   and os.access(self.root / name, os.X_OK) else None), \
             patch("subprocess.Popen", side_effect=AssertionError), \
             patch("socket.socket", side_effect=AssertionError), \
             redirect_stdout(output), self.assertRaises(SystemExit) as result:
            runpy.run_path(str(self.command), run_name="__main__")
        self.assertEqual(result.exception.code, expected, output.getvalue())
        self.assertNotIn(str(self.root), output.getvalue())
        self.assertNotIn("private-", output.getvalue())
        return output.getvalue()

    def test_selected_socket_versions_and_local_conflicts(self):
        self.bind(self.root / "private-display")
        self.bind(self.root / "private-niri")
        self.env.update(NIRI_SOCKET=str(self.root / "private-niri"),
                        HYPRLAND_INSTANCE_SIGNATURE="private-id", XDG_CURRENT_DESKTOP="Niri")
        (self.root / "quickshell-git-0.2.1-1").mkdir()
        for pid, name in enumerate(("qs", "quickshell", "bluetoothd", "sddm", "private-process")):
            directory = self.root / "proc" / str(pid)
            directory.mkdir(parents=True)
            (directory / "comm").write_text(name + "\n")
        report = json.loads(self.doctor(0, "--json"))
        self.assertEqual(report["versions"]["Fenestra base"], "v0.4.1")
        self.assertEqual(report["versions"]["quickshell-git (Arch)"], "0.2.1-1")
        self.assertEqual(report["sockets"], {"Wayland": "present", "Niri": "present"})
        self.assertEqual(report["services"]["bluetooth"], "running")
        self.assertIn("Multiple Quickshell", str(report["warnings"]))
        self.assertIn("display-manager", str(report["warnings"]))
        self.env["XDG_CURRENT_DESKTOP"] = "Hyprland"
        hypr = self.root / "hypr/private-id"
        self.bind(hypr / ".socket.sock")
        self.assertEqual(json.loads(self.doctor(1, "--json"))["sockets"]["Hyprland events"], "missing")
        self.bind(hypr / ".socket2.sock")
        (self.root / "niri").unlink()
        self.assertEqual(json.loads(self.doctor(0, "--json"))["sockets"]["Hyprland events"], "present")

    def test_bad_settings_missing_runtime_and_no_writes(self):
        (self.root / "qs").unlink()
        (self.target / "bar-config.json").write_text("{private-value")
        (self.target / "release-version.json").unlink()
        os.mkfifo(self.target / "release-version.json")
        (self.target / "tools").mkdir()
        (self.target / "tools/health.py").write_text("raise AssertionError()")
        before = {p: p.stat().st_mtime_ns for p in self.root.rglob("*")}
        text = self.doctor(1)
        self.assertIn("bar-config.json invalid", text)
        self.assertIn("--modules base --dry-run", text)
        self.assertIn("qs missing", text)
        self.assertEqual(before, {p: p.stat().st_mtime_ns for p in self.root.rglob("*")})
