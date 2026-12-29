"""Reviewed shell payloads and snippets, with no system or session entry points."""
from contextlib import redirect_stdout
import io
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
with patch.dict(sys.modules), patch.object(sys, "path", [str(ROOT / "shell/tools"), *sys.path]):
    import installer

maintenance = installer.maint


class ReviewedPayload(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        home = Path(tmp.name)
        self.target = home / "config/quickshell"
        self.source = home / "checkout/shell"
        (self.source / "tools").mkdir(parents=True)
        for name in ("niri-binds.py", "shell_updates.py"):
            shutil.copyfile(ROOT / "shell/tools" / name, self.source / "tools" / name)
        (self.source / ".fenestra-revision").write_text("a" * 40)
        (self.source / "BarConfig.qml").write_text("ab")
        (self.source / "shell.qml").write_text("c")
        env = dict(HOME=str(home), XDG_CONFIG_HOME=str(self.target.parent), PATH=os.defpath,
                   GIT_CONFIG_NOSYSTEM="1", PYTHONDONTWRITEBYTECODE="1")
        for guard in (patch.dict(os.environ, env, clear=True), patch.object(installer, "SOURCE", self.source),
                      patch.object(maintenance, "SOURCE", self.source)):
            guard.start()
            self.addCleanup(guard.stop)
        self.args = SimpleNamespace(action="copy", operation="plan", target=self.target,
                                    keys=False, integration=False, launch=False)

    def review(self, operation):
        output = io.StringIO()
        self.args.operation = "plan"
        with redirect_stdout(output):
            operation(self.args)
        self.args.operation = "verify"
        digest, = (line.split()[-1] for line in output.getvalue().splitlines() if " SHA256: " in line)
        self.assertRegex(digest, r"^[0-9a-f]{64}$")
        return digest

    def test_hash_covers_file_boundaries_modes_names_and_stamp(self):
        for action in ("copy", "link", "update"):
            self.args.action = action
            self.args.expected_release = self.review(installer.release)
            installer.release(self.args)
            for name, value in (("BarConfig.qml", "a"), ("shell.qml", "bc")):
                (self.source / name).write_text(value)
            with self.assertRaisesRegex(ValueError, "changed"):
                installer.release(self.args)
            (self.source / "BarConfig.qml").write_text("ab")
            (self.source / "shell.qml").write_text("c")
        for change in (lambda: (self.source / "shell.qml").chmod(0o755),
                       lambda: (self.source / "shell.qml").rename(self.source / "other.qml"),
                       lambda: (self.source / ".fenestra-revision").write_text("b" * 40)):
            self.args.expected_release = self.review(installer.release)
            change()
            with self.assertRaisesRegex(ValueError, "changed"):
                installer.release(self.args)

    def test_substituted_release_link_is_rejected(self):
        self.args.expected_release = self.review(installer.release)
        tools = self.source / "tools"
        tools.rename(self.source / "moved")
        tools.symlink_to("moved")
        with self.assertRaisesRegex(ValueError, "Unsupported release"):
            installer.release(self.args)

    def test_stage_rechecked_before_exchange(self):
        self.target.mkdir(parents=True)
        (self.target / "shell.qml").write_text("old")
        (self.target / "BarConfig.qml").touch()
        expected = self.review(installer.release)
        copytree = shutil.copytree

        def tamper(source, dest, *args, **kwargs):
            result = copytree(source, dest, *args, **kwargs)
            if source == self.source:
                (dest / "shell.qml").write_text("changed")
            return result

        with patch.object(shutil, "copytree", tamper), patch.object(maintenance, "exchange") as exchange:
            with self.assertRaisesRegex(ValueError, "Staged release changed"):
                maintenance.update(self.target, expected_release=expected)
            exchange.assert_not_called()
        self.assertEqual((self.target / "shell.qml").read_text(), "old")

    def test_substituted_stamp_helper_does_not_run_during_staging(self):
        helper = self.source / "tools/shell_updates.py"
        expected = self.review(installer.release)
        copytree = shutil.copytree

        def tamper(source, dest, *args, **kwargs):
            if source == self.source:
                helper.write_text("raise AssertionError('replacement executed')")
            return copytree(source, dest, *args, **kwargs)

        with patch.object(shutil, "copytree", tamper), self.assertRaisesRegex(ValueError, "Staged release changed"):
            maintenance.stage(self.target, expected_release=expected)

    def test_reviewed_copy_update_and_rollback_preserve_runtime(self):
        helptext = subprocess.check_output(["mv", "--help"], text=True)
        if "--exchange" not in helptext or "--no-copy" not in helptext:
            self.skipTest("GNU mv with atomic exchange unavailable")
        (self.source / "language.json").write_text("private checkout")
        maintenance.stage(self.target, expected_release=self.review(installer.release))
        self.assertFalse((self.target / "language.json").exists())
        (self.target / "language.json").write_text('{"language":"ru"}')
        (self.target / "profiles").mkdir()
        (self.target / "profiles/work.json").write_text("{}")
        (self.target / ".last-wallpaper-path").symlink_to("../offline")
        (self.source / "shell.qml").write_text("new")
        self.args.action = "update"
        self.args.snapshot = maintenance.update(self.target, expected_release=self.review(installer.release))
        self.assertEqual((self.target / "shell.qml").read_text(), "new")
        self.args.action = "rollback"
        expected = self.review(installer.release)
        old = self.target.parent / self.args.snapshot / "quickshell/shell.qml"
        old.write_text("changed")
        with self.assertRaisesRegex(ValueError, "Recovery copy changed"):
            maintenance.rollback(self.target, self.args.snapshot, expected)
        self.assertEqual((self.target / "shell.qml").read_text(), "new")
        old.write_text("c")
        for tree in (old.parent, self.target):
            self.assertEqual((tree / "language.json").read_text(), '{"language":"ru"}')
            self.assertEqual((tree / "profiles/work.json").read_text(), "{}")
            self.assertEqual(os.readlink(tree / ".last-wallpaper-path"), "../offline")
        maintenance.rollback(self.target, self.args.snapshot, expected)
        self.assertEqual((self.target / "shell.qml").read_text(), "c")

    def test_snippets_bind_full_input_before_render_or_write(self):
        lua = self.source.parent / "integrations/hyprland/fenestra.lua"
        lua.parent.mkdir(parents=True)
        shutil.copyfile(ROOT / "integrations/hyprland/fenestra.lua", lua)
        self.args.keys = self.args.integration = True
        self.args.action = "none"
        for backend, source, extra in (("hyprland", lua, b"\n-- ignored\n"),
                                       ("niri", self.source / "tools/niri-binds.py", b"\nraise AssertionError()\n")):
            self.args.backend = backend
            self.args.expected_snippets = self.review(installer.additions)
            data = source.read_bytes()
            source.write_bytes(data + extra)
            with self.assertRaisesRegex(ValueError, "Snippet source changed"):
                installer.additions(self.args, write=True)
            directory = self.target.parent / "fenestra/integrations"
            self.assertFalse(list(directory.glob(backend + "-*")))
            source.unlink()
            other = source.with_suffix(".input")
            other.write_bytes(data)
            source.symlink_to(other)
            with self.assertRaisesRegex(ValueError, "Unsupported snippet"):
                installer.additions(self.args, write=True)
            source.unlink()
            source.write_bytes(data)
            installer.additions(self.args, write=True)
            self.assertEqual(len(list(directory.glob(backend + "-*"))), 2)
