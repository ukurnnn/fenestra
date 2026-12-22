"""Private diagnostics and deploy recovery use only throwaway files."""
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[1] / "shell/tools/maintenance.py"
spec = importlib.util.spec_from_file_location("fenestra_diagnostic_maintenance", SOURCE)
maintenance = importlib.util.module_from_spec(spec)
spec.loader.exec_module(maintenance)


class DiagnosticsTests(unittest.TestCase):
    def setUp(self):
        # Match the sibling imports available when invoking the real script.
        search_path = patch.object(sys, "path", [str(SOURCE.parent), *sys.path])
        search_path.start()
        self.addCleanup(search_path.stop)

    def test_doctor_tracks_only_commands_needed_by_the_active_compositor(self):
        with tempfile.TemporaryDirectory() as tmp:
            niri = {"NIRI_SOCKET": str(Path(tmp) / "private.sock")}
            hypr = {"XDG_RUNTIME_DIR": tmp, "HYPRLAND_INSTANCE_SIGNATURE": "private-ID"}
            for marker, expected in [({}, "unknown"), (niri, "niri"), (hypr, "hyprland"),
                                     ({**niri, **hypr}, "unknown"),
                                     ({**niri, **hypr, "XDG_CURRENT_DESKTOP": "Hyprland"}, "hyprland")]:
                with self.subTest(session=expected), patch.dict(os.environ, marker, clear=True), \
                     patch.object(maintenance.shutil, "which", return_value=None):
                    report = maintenance.diagnostic_report(Path(tmp))
                    self.assertEqual(report["compositor"], expected)
                    self.assertEqual("niri" in report["tools"], expected == "niri")
                    self.assertNotIn("hyprctl", report["tools"])  # native IPC, not a required CLI
                    self.assertNotIn(tmp, json.dumps(report))
                    self.assertNotIn("private-ID", json.dumps(report))

    def test_safe_mode_disables_extensions_automation_and_update_checks(self):
        def stage(dest):
            dest.mkdir(parents=True)
            (dest / "ui-style.default.json").write_text('{}')
        with patch.object(maintenance, "stage", side_effect=stage), \
             patch.object(maintenance.subprocess, "run") as launch:
            launch.return_value.returncode = 0
            self.assertEqual(maintenance.safe(), 0)
        env = launch.call_args.kwargs["env"]
        for flag in ("FENESTRA_NO_EXTENSIONS", "FENESTRA_NO_AUTOMATION", "FENESTRA_NO_SHELL_UPDATE_CHECK"):
            self.assertEqual(env[flag], "1")
        self.assertEqual(env["QT_QUICK_BACKEND"], "software")

    def test_only_allowlisted_status_no_values_or_private_paths(self):
        with tempfile.TemporaryDirectory() as tmp:
            config = Path(tmp) / "quickshell"
            config.mkdir()
            (config / "shell.qml").touch()
            (config / "BarConfig.qml").touch()
            (config / "language.json").write_text('{"secret":"DO_NOT_EXPORT"}')
            (config / "bar-config.json").write_text('{ DO_NOT_EXPORT')
            (config / "weather.json").write_text('{"x": NaN}')
            (config / "dock-config.json").write_text('[]')
            (config / "DO_NOT_EXPORT.json").write_text('{')
            (config / "font-config.json").symlink_to(config / "language.json")
            os.mkfifo(config / "widget-config.json")
            (config / "screenshot-config.json").write_bytes(b"_" * (maintenance.MAX_SETTING_BYTES + 1))
            environment = dict(os.environ, XDG_CONFIG_HOME=tmp, HOME=tmp)
            for key in ("NIRI_SOCKET", "HYPRLAND_INSTANCE_SIGNATURE", "XDG_CURRENT_DESKTOP"):
                environment.pop(key, None)
            before = {p.name: p.lstat().st_mtime_ns for p in config.iterdir()}
            output = subprocess.run([sys.executable, "-B", SOURCE, "doctor", "--json"],
                                    env=environment, capture_output=True, text=True, timeout=3)
            self.assertEqual(output.returncode, 1, output)
            self.assertNotIn("DO_NOT_EXPORT", output.stdout + output.stderr)
            self.assertNotIn(tmp, output.stdout + output.stderr)
            self.assertEqual(output.stderr, "")
            report = json.loads(output.stdout)
            self.assertEqual(report["install"], "directory")
            self.assertEqual(report["compositor"], "unknown")
            self.assertEqual(set(report["tools"]), set(maintenance.CHECK_TOOLS))
            self.assertTrue(all(type(v) is bool for v in report["tools"].values()))
            self.assertEqual(set(report["settings"]), set(maintenance.CHECK_SETTINGS))
            expected = {"language.json": "ok", "bar-config.json": "invalid", "weather.json": "invalid",
                        "dock-config.json": "invalid", "font-config.json": "unchecked",
                        "widget-config.json": "unchecked", "screenshot-config.json": "unchecked",
                        "ui-style.json": "unset"}
            for name, state in expected.items():
                self.assertEqual(report["settings"][name], state)
            plain = subprocess.run([sys.executable, "-B", SOURCE, "doctor"], env=environment,
                                   capture_output=True, text=True, timeout=3)
            self.assertEqual(plain.returncode, 1, plain)
            self.assertNotIn("DO_NOT_EXPORT", plain.stdout + plain.stderr)
            self.assertNotIn(tmp, plain.stdout + plain.stderr)
            self.assertIn("bar-config.json invalid", plain.stdout)
            self.assertEqual(before, {p.name: p.lstat().st_mtime_ns for p in config.iterdir()})

    def test_missing_install_or_optional_tools_does_not_invent_invalid_files(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(maintenance.shutil, "which", return_value=None):
            target = Path(tmp) / "quickshell"
            report = maintenance.diagnostic_report(target)
            self.assertEqual(report["install"], "missing")
            self.assertEqual(set(report["settings"].values()), {"unset"})
            self.assertEqual(set(report["tools"].values()), {False})
            self.assertFalse(target.exists())

    def test_relative_link_survives_update_and_two_rollback_exchanges(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            target = root / "config/quickshell"
            target.parent.mkdir()
            old = root / "sources/previous"
            old.mkdir(parents=True)
            (old / "shell.qml").write_text("previous")
            (old / "BarConfig.qml").touch()
            relative = "../sources/previous"
            target.symlink_to(relative)
            self.assertEqual(maintenance.diagnostic_report(target)["install"], "linked")
            slot = maintenance.update(target)
            self.assertFalse(target.is_symlink())
            self.assertFalse((target.parent / slot / "quickshell/shell.qml").exists())
            maintenance.rollback(target, slot)
            self.assertEqual(os.readlink(target), relative)
            self.assertEqual((target / "shell.qml").read_text(), "previous")
            maintenance.rollback(target, slot)
            self.assertFalse(target.is_symlink())
            self.assertNotEqual((target / "shell.qml").read_text(), "previous")

    def test_safe_profile_does_not_load_extensions_or_check_shell_releases(self):
        def fixture(shell):
            shell.mkdir(parents=True)
            (shell / "ui-style.default.json").write_text("{}")

        def launch(argv, env):
            self.assertEqual(argv[0], "qs")
            self.assertEqual(env["QT_QUICK_BACKEND"], "software")
            self.assertEqual(env["FENESTRA_NO_EXTENSIONS"], "1")
            self.assertEqual(env["FENESTRA_NO_SHELL_UPDATE_CHECK"], "1")
            settings = json.loads((Path(argv[-1]).parent / "ui-style.json").read_text())
            self.assertEqual(settings["uiStyle"], "classic")
            self.assertFalse(settings["sheenEnabled"] or settings["glassBlur"])
            return subprocess.CompletedProcess(argv, 0)

        with patch.object(maintenance, "stage", fixture), patch.object(maintenance.subprocess, "run", launch):
            self.assertEqual(maintenance.safe(), 0)

    def test_interrupted_exchange_never_confuses_staged_code_with_old_shell(self):
        child = """
import importlib.util, os, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location('maint', sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
exchange = m.exchange
def interrupt(target, backup):
    if sys.argv[3] == 'after':
        exchange(target, backup)
    os._exit(79)
m.exchange = interrupt
m.update(Path(sys.argv[2]))
"""
        for phase in ("before", "after"):
            with self.subTest(phase=phase), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                old = root / "old"
                old.mkdir()
                (old / "shell.qml").write_text("old shell")
                (old / "BarConfig.qml").touch()
                target = root / "quickshell"
                target.symlink_to("old")
                proc = subprocess.run([sys.executable, "-B", "-c", child, SOURCE, target, phase],
                                      capture_output=True, timeout=10)
                self.assertEqual(proc.returncode, 79, proc.stderr)
                slot, = root.glob("fenestra-recovery-*")
                self.assertTrue((slot / ".preparing").exists())
                if phase == "before":
                    # Even a complete staged shell is not offered as a rollback.
                    with self.assertRaisesRegex(ValueError, "Incomplete staging"):
                        maintenance.rollback(target, slot.name)
                else:
                    self.assertFalse(target.is_symlink())
                    maintenance.rollback(target, slot.name)
                self.assertEqual(os.readlink(target), "old")
                self.assertEqual((target / "shell.qml").read_text(), "old shell")
