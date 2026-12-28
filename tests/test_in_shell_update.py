"""Local synthetic Git histories and isolated lifecycle tests for the updater."""
import importlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

TOOLS = Path(__file__).resolve().parents[1] / "shell" / "tools"
sys.path.insert(0, str(TOOLS))
up = importlib.import_module("in_shell_update")

MAIN = '''import Quickshell
ShellRoot {
    IpcHandler { target: "controlcenter"; function isOpen(): bool { return false }; function open(page: string): void {} }
    IpcHandler { target: "screenshot"; function status(): string { return "idle" } }
}
'''.replace('import Quickshell\n','import Quickshell\nimport Quickshell.Io\n').replace('false };','false }')


class FakeShell:
    def __init__(self, fail_start=False, busy=False):
        self.events = []
        self.fail_start = fail_start
        self.busy = busy
    def one(self): return "oldid"
    def safe_to_stop(self, instance):
        if self.busy: raise up.UpdateError("busy-shell")
        self.events.append("safe")
    def instances(self, path=None): return []
    def stop(self, instance): self.events.append("stop")
    def start(self):
        self.events.append("start")
        if self.fail_start:
            self.fail_start = False
            raise up.UpdateError("start")
    def stop_new(self): self.events.append("stop-new")
    def show_updates(self): self.events.append("show")


class UpdaterTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="fenestra-updater-test-")
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.repo = self.base / "upstream"
        self.repo.mkdir()
        self.target = self.base / "config" / "quickshell"
        self.target.parent.mkdir()
        self.state = self.base / "state" / "update.json"
        self.git("init", "-q", "-b", "master")
        src = self.repo / "shell"; src.mkdir()
        (self.repo / ".gitattributes").write_text("shell/.fenestra-revision export-subst\n")
        (src / ".fenestra-revision").write_text("$Format:%H$\n")
        (src / "shell.qml").write_text(MAIN + "// old\n")
        (src / "BarConfig.qml").write_text("import QtQuick\nItem {}\n")
        (src / "LockScreen.qml").write_text("import Quickshell\nShellRoot {}\n")
        self.old_release = json.dumps({"tag": "v0.2.0", "revision": "a" * 40}) + "\n"
        self.new_release = json.dumps({"tag": "v0.2.1", "revision": "b" * 40}) + "\n"
        (src / "release-version.json").write_text(self.old_release)
        self.git("add", "."); self.git("commit", "-qm", "old")
        self.old = self.git("rev-parse", "HEAD").strip()
        up.extract_snapshot(self.repo, self.old, self.base / "old.tar", self.target)
        (self.target / "bar-config.json").write_text('{"position":"left"}')
        (self.target / "profiles").mkdir()
        (self.target / "profiles" / "sample.json").write_text('{"name":"test"}')
        (src / "shell.qml").write_text(MAIN + "// updated\n")
        (src / "release-version.json").write_text(self.new_release)
        self.git("add", "."); self.git("commit", "-qm", "new")
        self.new = self.git("rev-parse", "HEAD").strip()
        self.git("update-ref", "refs/remotes/origin/master", self.new)
        self.rec = {"operation":"1234567890123", "phase":"idle"}

    def git(self, *args):
        return subprocess.check_output(["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-C", str(self.repo), *args], text=True)

    def run_update(self, shell=None):
        shell = shell or FakeShell()
        up.apply(self.target, self.state, self.rec, self.old, self.new, shell, lambda _: self.repo)
        return shell, up.read_record(self.state)

    def require_exchange(self):
        flags = subprocess.check_output(["mv", "--help"], text=True)
        if "--exchange" not in flags or "--no-copy" not in flags:
            self.skipTest("requires GNU mv with atomic exchange")

    def test_apply_and_manual_rollback_preserve_runtime_and_backup(self):
        self.require_exchange()
        fake, state = self.run_update()
        self.assertEqual(state["phase"], "done")
        self.assertEqual(up.marker(self.target), self.new)
        self.assertEqual((self.target / "release-version.json").read_text(), self.new_release)
        self.assertEqual((self.target / "bar-config.json").read_text(), '{"position":"left"}')
        self.assertTrue((self.target / "profiles/sample.json").is_file())
        self.assertTrue(up.recovery_valid(self.target, state))
        self.assertEqual(fake.events, ["safe", "safe", "stop", "start", "show"])
        slot = self.target.parent / state["recovery"]["name"] / "quickshell"
        self.assertEqual(up.marker(slot), self.old)
        self.assertEqual((slot / "release-version.json").read_text(), self.old_release)
        (self.target / "bar-config.json").write_text('{"position":"right"}')
        up.manual_rollback(self.target, self.state, state, self.new, FakeShell())
        self.assertEqual(up.marker(self.target), self.old)
        self.assertEqual((self.target / "release-version.json").read_text(), self.old_release)
        self.assertEqual((self.target / "bar-config.json").read_text(), '{"position":"left"}')
        self.assertEqual((slot / "bar-config.json").read_text(), '{"position":"right"}')
        self.assertEqual(up.read_record(self.state)["phase"], "rollback-done")

    def test_apply_and_rollback_keep_runtime_links_and_configguard_recovery(self):
        self.require_exchange()
        dotfiles = self.target.parent / "dotfiles"
        dotfiles.mkdir()
        self.target.chmod(0o700)
        (dotfiles / "lang").write_text('{"language":"ru"}')
        (self.target / "language.json").symlink_to("../dotfiles/lang")
        (self.target / "profiles" / "later.json").symlink_to("../../dotfiles/later")
        (self.target / "bar-config.json.bak").write_bytes(b"saved before auto-repair")
        previous = self.target / ".before-import-123"
        previous.mkdir(mode=0o700)
        (previous / "bar-config.json").write_bytes(b"saved before import")
        _, state = self.run_update()
        self.assertEqual(state["phase"], "done")
        self.assertEqual(self.target.stat().st_mode & 0o777, 0o700)
        self.assertEqual(os.readlink(self.target / "language.json"), "../dotfiles/lang")
        self.assertEqual((self.target / "bar-config.json.bak").read_bytes(), b"saved before auto-repair")
        self.assertEqual((previous / "bar-config.json").read_bytes(), b"saved before import")
        (dotfiles / "later").write_text("online")
        self.assertEqual((self.target / "profiles/later.json").read_text(), "online")
        up.manual_rollback(self.target, self.state, state, self.new, FakeShell())
        self.assertEqual(up.marker(self.target), self.old)
        self.assertEqual(os.readlink(self.target / "profiles/later.json"), "../../dotfiles/later")

    def test_legacy_recovery_is_scoped_and_does_not_replace_or_resurrect(self):
        self.require_exchange()
        _, state = self.run_update()
        old = self.target.parent / state["recovery"]["name"] / "quickshell"
        snapshot = old / ".before-import-123"
        snapshot.mkdir()
        (snapshot / "bar-config.json").write_bytes(b"snapshot")
        (snapshot / "dock-config.json").symlink_to(self.target / "bar-config.json")
        (snapshot / "unknown").touch()
        (old / ".before-import-link").symlink_to(snapshot)
        (old / ".before-import-existing").mkdir()
        (self.target / ".before-import-existing").mkdir()
        sentinel = self.target / ".before-import-existing" / "keep"
        sentinel.touch()
        self.assertFalse(up.needs_imports(self.target, state))
        with patch.object(up, "LEGACY_041", self.old):
            self.assertTrue(up.needs_imports(self.target, state))
            up.recover_imports(self.target, self.state)
            restored = self.target / snapshot.name
            self.assertEqual(list(restored.iterdir()), [restored / "bar-config.json"])
            self.assertEqual((restored / "bar-config.json").read_bytes(), b"snapshot")
            self.assertFalse((self.target / ".before-import-link").exists())
            self.assertTrue(sentinel.exists())
            shutil.rmtree(restored)
            up.recover_imports(self.target, self.state)
            self.assertFalse(restored.exists())

    def test_settings_link_to_unmigrated_local_file_keeps_original_install(self):
        (self.target / "custom-settings").write_text("only copy")
        link = self.target / "language.json"
        link.symlink_to("custom-settings")
        _, state = self.run_update()
        self.assertEqual(state["error"], "settings-conflict")
        self.assertEqual(state["phase"], "failed")
        self.assertEqual(up.marker(self.target), self.old)
        self.assertEqual(link.read_text(), "only copy")

    def test_failed_launch_rolls_back_automatically(self):
        self.require_exchange()
        fake, state = self.run_update(FakeShell(fail_start=True))
        self.assertEqual(state["phase"], "rolled-back")
        self.assertEqual(up.marker(self.target), self.old)
        self.assertEqual((self.target / "bar-config.json").read_text(), '{"position":"left"}')
        self.assertIn("stop-new", fake.events)
        self.assertEqual(fake.events.count("start"), 2)

    def test_code_changes_refused_before_stopping(self):
        (self.target / "shell.qml").write_text("local edit")
        fake, state = self.run_update()
        self.assertEqual(state["error"], "local-changes")
        self.assertNotIn("stop", fake.events)
        self.assertEqual((self.target / "shell.qml").read_text(), "local edit")

    def test_stale_master_and_busy_capture_refused(self):
        self.git("update-ref", "refs/remotes/origin/master", self.old)
        fake, state = self.run_update()
        self.assertEqual(state["error"], "stale")
        self.assertNotIn("stop", fake.events)
        fake, state = self.run_update(FakeShell(busy=True))
        self.assertEqual(state["error"], "busy-shell")
        self.assertNotIn("stop", fake.events)

    def test_linked_copy_and_unknown_revision_are_unavailable(self):
        link = self.base / "linked"; link.symlink_to(self.target, target_is_directory=True)
        with patch.dict(os.environ, {"FENESTRA_NO_SHELL_UPDATE_CHECK":"0"}):
            self.assertEqual(up.capability(link, self.target), "copy-only")
            (self.target / ".fenestra-revision").unlink()
            self.assertEqual(up.capability(self.target, self.target), "unknown")

    def test_archive_path_traversal_and_symlink_are_rejected(self):
        for path in ("../shell/foo", "shell/../escape", "/shell/escape"):
            with self.assertRaises(up.UpdateError): up.safe_relative(path)
        (self.repo / "shell/unsafe").symlink_to("/etc/passwd")
        self.git("add", "."); self.git("commit", "-qm", "link")
        revision = self.git("rev-parse", "HEAD").strip()
        with self.assertRaises(up.UpdateError):
            up.extract_snapshot(self.repo, revision, self.base / "bad.tar", self.base / "bad")

    def test_preservation_failure_keeps_original_shell(self):
        fake = FakeShell()
        with patch.object(up, "preserve_runtime", side_effect=up.UpdateError("settings-conflict")):
            _, state = self.run_update(fake)
        self.assertEqual(state["phase"], "failed")
        self.assertEqual(up.marker(self.target), self.old)
        self.assertEqual(fake.events.count("start"), 1)


