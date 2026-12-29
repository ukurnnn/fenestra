"""Private filesystem and simulated ownership. Never use sudo, real /etc or a login service."""
from contextlib import redirect_stdout
import importlib.util
import io
import os
from pathlib import Path
import shutil
import signal
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("deployment", ROOT / "greeter/deployment.py")
g = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(g)


class DeploymentTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name)
        etc = self.base / "etc"
        etc.mkdir(mode=0o755)
        home = etc / "xdg/quickshell"
        store = home / ".fenestra-greeter"
        mock = patch.multiple(g, ROOT=(os.getuid(), os.getgid()), ETC=etc, STORE=store,
                              greeter_account=lambda: None,
                              PENDING=store / "pending", GREETER=home / "greeter",
                              POLKIT=etc / "polkit-1/rules.d" / g.RULE)
        mock.start()
        self.addCleanup(mock.stop)
        capture = redirect_stdout(io.StringIO())
        capture.__enter__()
        self.addCleanup(capture.__exit__, None, None, None)
        self.original = g.sources(ROOT / "greeter")
        self.files = {**self.original, g.MARKER: g.manifest(g.hashes(self.original))}

    def plan(self, action="install", files=None):
        state, _ = g.inspect(preview=True)
        return {**state, "action": action, "payload": g.hashes(files or self.files)}

    def install(self):
        return g.apply(self.plan(), self.files)

    def rollback(self, slot):
        return g.apply({"action": "rollback", "slot": slot}, {})

    def legacy(self, files=None):
        files = files or self.original
        g.GREETER.mkdir(parents=True)
        g.GREETER.chmod(0o755)
        g.POLKIT.parent.mkdir(parents=True)
        for name, data in files.items():
            path = g.POLKIT if name == g.RULE else g.GREETER / name
            path.write_bytes(data)
            path.chmod(g.mode(name))

    def tree(self):
        snapshot = {}
        for file in g.ETC.rglob("*"):
            if file.is_symlink():
                value = os.readlink(file)
            elif file.is_file():
                value = file.read_bytes()
            else:
                value = None
            st = file.lstat()
            snapshot[file] = st.st_ino, st.st_mode, st.st_uid, st.st_gid, value
        return snapshot

    def test_clean_repeat_update_rollback_and_uninstall(self):
        empty = self.install()
        current = self.tree()
        self.assertIsNone(self.install())
        self.assertEqual(self.tree(), current)
        self.assertEqual(g.pair(g.GREETER, g.POLKIT)[1], self.files)
        self.assertEqual((g.STORE / empty).stat().st_mode & 0o777, 0o700)
        changed = {**self.original, "shell.qml": b"next release", g.RULE: b"next rule"}
        changed[g.MARKER] = g.manifest(g.hashes(changed))
        slot = g.apply(self.plan(files=changed), changed)
        self.assertEqual(g.pair(g.GREETER, g.POLKIT)[1], changed)
        self.assertEqual(g.backup_pair(g.STORE / slot)[1], self.files)
        with self.assertRaisesRegex(ValueError, "does not match"):
            self.rollback(empty)
        self.rollback(slot)
        self.assertEqual(g.pair(g.GREETER, g.POLKIT)[1], self.files)
        removed = g.apply(self.plan("uninstall"), {})
        self.assertFalse(g.GREETER.exists() or g.POLKIT.exists())
        self.rollback(removed)
        self.assertEqual(g.pair(g.GREETER, g.POLKIT)[1], self.files)
        self.rollback(empty)
        self.assertFalse(g.GREETER.exists() or g.POLKIT.exists())

    def test_genuine_041_root_owned_and_rollback(self):
        revision = "34ac7080b6a07977a6caa22e909494273655114e"
        if subprocess.run(["git", "cat-file", "-e", revision], cwd=ROOT, capture_output=True).returncode:
            self.skipTest("No v0.4.1 history")
        old = {}
        for name in ("launch.sh", "shell.qml", "sessions.py", "palette.py", g.RULE):
            path = "shell/tools/greeter-palette.py" if name == "palette.py" else "greeter/" + name
            old[name] = subprocess.check_output(["git", "show", f"{revision}:{path}"], cwd=ROOT)
        self.legacy(old)
        self.assertIn("0.4.1", self.plan()["before"]["version"])
        slot = self.install()
        self.assertEqual(g.pair(g.GREETER, g.POLKIT)[1], self.files)
        self.rollback(slot)
        self.assertEqual(g.pair(g.GREETER, g.POLKIT)[1], old)

    def test_greeter_account_migration_and_exact_owner_restore(self):
        self.legacy()
        greeter = (31415, 31416)
        ownership = {path.stat().st_ino: greeter for path in [g.GREETER, *g.GREETER.iterdir()]}
        def chown(path, uid, gid):
            ownership[os.stat(path).st_ino] = (uid, gid)
        with patch.object(g, "owner", lambda st: ownership.get(st.st_ino, g.ROOT)), \
             patch.object(g, "greeter_account", return_value=greeter), \
             patch.object(os, "fchown", chown), patch.object(os, "chown", chown):
            previous = self.plan()["before"]
            self.assertEqual(previous["owner"], list(greeter))
            slot = self.install()
            self.assertEqual(self.plan()["before"]["owner"], list(g.ROOT))
            self.rollback(slot)
            self.assertEqual(self.plan()["before"], previous)

    def test_foreign_content_partial_pairs_and_unsafe_paths_never_mutate(self):
        def link(path):
            path.rename(self.base / "displaced")
            path.symlink_to(self.base / "displaced")
        def substitute_owner():
            return patch.object(g, "owner", lambda st: (98765, 98766))
        for change in (
                lambda: (g.GREETER / "other").touch(),
                lambda: (g.GREETER / "shell.qml").write_text("foreign"),
                lambda: (g.GREETER / "launch.sh").chmod(0o777),
                lambda: (g.GREETER / "sessions.py").unlink(),
                lambda: (g.GREETER / "sessions.py").replace(g.GREETER / "shell.qml"),
                lambda: (g.GREETER / "extra").mkdir(),
                lambda: (g.GREETER / "extra").symlink_to("missing"),
                lambda: g.POLKIT.write_text("foreign"),
                lambda: g.POLKIT.unlink(),
                lambda: shutil.rmtree(g.GREETER),
                lambda: g.POLKIT.chmod(0o666),
                lambda: link(g.POLKIT), lambda: link(g.POLKIT.parent),
                lambda: link(g.GREETER), lambda: link(g.GREETER.parent.parent),
                lambda: link(g.GREETER / "shell.qml"),
                lambda: os.link(g.GREETER / "shell.qml", self.base / "displaced"),
                lambda: g.STORE.symlink_to("missing"),
                lambda: g.GREETER.parent.chmod(0o777), substitute_owner):
            with self.subTest(line=change.__code__.co_firstlineno):
                self.legacy()
                plan = self.plan()
                result = change()
                if change is substitute_owner:
                    result.start()
                before = self.tree()
                with self.assertRaises((ValueError, OSError)):
                    self.plan()
                with self.assertRaises((ValueError, OSError)):
                    g.apply(plan, self.files)
                with self.assertRaises((ValueError, OSError)):
                    g.apply({**plan, "action": "uninstall"}, {})
                self.assertEqual(self.tree(), before)
                if change is substitute_owner:
                    result.stop()
                shutil.rmtree(g.ETC)
                g.ETC.mkdir()
                displaced = self.base / "displaced"
                if displaced.is_dir():
                    shutil.rmtree(displaced)
                else:
                    displaced.unlink(missing_ok=True)

    def test_manifest_rule_and_backup_tampering(self):
        self.legacy()
        slot = self.install()
        for path in (g.GREETER / g.MARKER, g.GREETER / "shell.qml", g.POLKIT):
            data = path.read_bytes()
            path.write_bytes(data + b" ")
            with self.assertRaises(ValueError):
                self.install()
            path.write_bytes(data)
        (g.STORE / slot / "greeter/shell.qml").write_text("tampered")
        before = self.tree()
        for name in (slot, "../" + slot, "backup-../../etc"):
            with self.assertRaises(ValueError):
                self.rollback(name)
            self.assertEqual(self.tree(), before)

    def test_review_binds_all_inputs_and_destination_identity(self):
        self.legacy()
        plan = self.plan()
        before = self.tree()
        for name in self.files:
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "hash mismatch"):
                g.apply(plan, {**self.files, name: b"changed"})
        self.assertEqual(self.tree(), before)
        new_rule = g.POLKIT.with_suffix(".new")
        shutil.copy2(g.POLKIT, new_rule)
        new_rule.replace(g.POLKIT)
        with self.assertRaisesRegex(ValueError, "changed after review"):
            g.apply(plan, self.files)
        self.assertFalse(g.STORE.exists())

    def test_hidden_polkit_must_be_verified_before_any_change(self):
        self.legacy()
        g.POLKIT.write_text("foreign")
        original = g.metadata
        def hidden(path):
            if path == g.POLKIT:
                raise PermissionError()
            return original(path)
        with patch.object(g, "metadata", hidden):
            plan = self.plan()
            self.assertTrue(g.inspect(preview=True)[1])
        before = self.tree()
        with self.assertRaisesRegex(ValueError, "Polkit"):
            g.apply(plan, self.files)
        self.assertEqual(self.tree(), before)

    def test_checkout_link_allowlist(self):
        for part in ("shell", "greeter"):
            shutil.copytree(ROOT / part, self.base / part, symlinks=True)
        src = self.base / "greeter"
        self.assertEqual(g.sources(src), self.original)
        for name in ("shell.qml", "palette.py", g.RULE):
            path = src / name
            path.rename(src / "original")
            path.symlink_to("original")
            with self.assertRaises((OSError, ValueError)):
                g.sources(src)
            (src / "original").replace(path)
        (self.base / "shell/lock").rename(self.base / "displaced")
        (self.base / "shell/lock").symlink_to(self.base / "displaced")
        with self.assertRaises(ValueError):
            g.sources(src)

    def test_write_and_publish_failures_restore_every_original_inode(self):
        for existing in (False, True):
            if existing:
                self.legacy()
            for operation, count in (("write_file", len(self.files) + 1), ("rename", 4)):
                original = getattr(g, operation)
                for failure in range(1, count + 1):
                    with self.subTest(existing=existing, operation=operation, failure=failure):
                        calls = 0

                        def fail(*args, **kwargs):
                            nonlocal calls
                            calls += 1
                            if calls == failure:
                                raise OSError("injected failure")
                            return original(*args, **kwargs)

                        before = self.tree()
                        with patch.object(g, operation, fail), self.assertRaisesRegex(OSError, "injected"):
                            self.install()
                        self.assertEqual(self.tree(), before)

    def test_publish_validation_failure_and_interrupt(self):
        self.legacy()
        before = self.tree()
        original = g.rename
        for exc in (KeyboardInterrupt, OSError):
            for point in (g.GREETER, g.POLKIT):
                def fail_after(source, dest, **kwargs):
                    nonlocal failed
                    original(source, dest, **kwargs)
                    if dest == point and not failed:
                        failed = True
                        raise exc()
                failed = False
                with patch.object(g, "rename", fail_after), self.assertRaises(exc):
                    self.install()
                self.assertEqual(self.tree(), before)
        check = g.backup_pair

        def bad_backup(work):
            if work == g.PENDING:
                raise ValueError("publication check")
            return check(work)
        with patch.object(g, "backup_pair", bad_backup), self.assertRaisesRegex(ValueError, "publication check"):
            self.install()
        self.assertEqual(self.tree(), before)

    def test_partial_uninstall_and_partial_rollback_are_reversible(self):
        self.legacy()
        slot = self.install()
        before = self.tree()
        rename = g.rename
        def fail(source, dest, **kwargs):
            if g.POLKIT in (source, dest):
                raise OSError("polkit failure")
            rename(source, dest, **kwargs)
        with patch.object(g, "rename", fail):
            with self.assertRaisesRegex(OSError, "polkit failure"):
                g.apply(self.plan("uninstall"), {})
            self.assertEqual(self.tree(), before)
            with self.assertRaisesRegex(OSError, "polkit failure"):
                self.rollback(slot)
            self.assertEqual(self.tree(), before)

    def test_failed_undo_keeps_journal_and_blocks_new_writes(self):
        self.legacy()
        before = self.tree()
        rename = g.rename
        def fail(source, dest, **kwargs):
            if dest == g.POLKIT or (dest == g.GREETER and (dest / g.MARKER).exists()):
                raise OSError("device busy")
            rename(source, dest, **kwargs)
        with patch.object(g, "rename", fail), self.assertRaisesRegex(RuntimeError, "--recover"):
            self.install()
        self.assertTrue(g.PENDING.exists())
        with self.assertRaisesRegex(ValueError, "--recover"):
            self.install()
        extra = g.PENDING / "greeter/unknown"
        extra.touch()
        partial = self.tree()
        with self.assertRaisesRegex(ValueError, "Unknown files"):
            g.apply({"action": "recover"}, {})
        self.assertEqual(self.tree(), partial)
        extra.unlink()
        g.apply({"action": "recover"}, {})
        self.assertFalse(g.PENDING.exists())
        self.assertEqual({k: v for k, v in self.tree().items() if k != g.STORE}, before)

    def test_sigkill_after_each_move_then_recover_from_disk(self):
        self.legacy()
        before = g.pair(g.GREETER, g.POLKIT)
        original = g.rename
        for point in (g.PENDING, g.GREETER, g.POLKIT):
            with self.subTest(point=point):
                def crash(source, dest, **kwargs):
                    original(source, dest, **kwargs)
                    if dest == point:
                        os.kill(os.getpid(), signal.SIGKILL)
                pid = os.fork()
                if pid == 0:
                    try:
                        with patch.object(g, "rename", crash):
                            self.install()
                    finally:
                        os._exit(99)
                self.assertEqual(os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]), -signal.SIGKILL)
                self.assertTrue(g.PENDING.is_dir())
                g.apply({"action": "recover"}, {})
                self.assertEqual(g.pair(g.GREETER, g.POLKIT), before)
                self.assertFalse(g.PENDING.exists())
                g.apply({"action": "recover"}, {})

    def test_changed_checkout_or_plan_blocks_sudo(self):
        for part in ("shell", "greeter"):
            shutil.copytree(ROOT / part, self.base / part, symlinks=True)
        src = self.base / "greeter"
        with patch.object(g, "__file__", str(src / "deployment.py")), patch.object(subprocess, "run") as sudo:
            report = io.StringIO()
            with redirect_stdout(report):
                g.main("plan", "", "")
            digest = report.getvalue().split("Greeter SHA256: ")[1].strip()
            g.main("verify", digest, "")
            with self.assertRaisesRegex(ValueError, "changed after review"):
                g.main("install", "0" * 64, "")
            for name in (*self.original, "deploy.sh", "deployment.py"):
                with self.subTest(name=name):
                    path = src / name
                    data = path.read_bytes()
                    path.write_bytes(data + b"\n")
                    with self.assertRaisesRegex(ValueError, "changed after review"):
                        g.main("install", digest, "")
                    path.write_bytes(data)
            sudo.assert_not_called()
        self.assertEqual(self.tree(), {})

    def test_deferred_check_before_combined_install_is_read_only(self):
        self.legacy()
        original = g.metadata
        def hidden(path):
            if path == g.POLKIT:
                raise PermissionError()
            return original(path)
        with patch.object(g, "metadata", hidden), patch.object(subprocess, "run") as sudo:
            report = io.StringIO()
            with redirect_stdout(report):
                g.main("plan", "", "")
            sudo.assert_not_called()
            self.assertIn("restricted", report.getvalue())
            digest = report.getvalue().split("Greeter SHA256: ")[1].strip()
            sudo.return_value.returncode = 0
            with self.assertRaises(SystemExit):
                g.main("verify", digest, "")
            command, = sudo.call_args.args
            packet = sudo.call_args.kwargs["input"]
            engine_length = int(command[-3])
            self.assertEqual(g.sha(packet[:engine_length]), command[-2])
            message = packet[engine_length:]
            self.assertEqual(g.sha(message), command[-1])
            plan, files = g.json.loads(message)
            self.assertEqual((plan["action"], files), ("verify", {}))
        before = self.tree()
        g.apply(plan, files)
        self.assertEqual(self.tree(), before)
        g.POLKIT.write_text("foreign")
        with self.assertRaisesRegex(ValueError, "Polkit"):
            g.apply(plan, files)

    def test_open_legacy_handle_cannot_republish_changed_backup(self):
        self.legacy()
        rename = g.rename
        with (g.GREETER / "shell.qml").open("ab") as stale:
            def tamper(source, dest, **kwargs):
                rename(source, dest, **kwargs)
                if dest == g.GREETER:
                    stale.write(b"changed")
                    stale.flush()
                    raise OSError("interrupted")
            with patch.object(g, "rename", tamper), self.assertRaisesRegex(RuntimeError, "--recover"):
                self.install()
        self.assertEqual((g.GREETER / "shell.qml").read_bytes(), self.original["shell.qml"])
        self.assertTrue(g.PENDING.exists())
        with self.assertRaises(ValueError):
            g.apply({"action": "recover"}, {})

    def test_final_sync_failure_reports_committed_slot(self):
        self.legacy()
        sync = g.sync_dir
        def fail(path):
            if path == g.STORE and list(path.glob("backup-*")):
                raise OSError("I/O error")
            sync(path)
        with patch.object(g, "sync_dir", fail), self.assertRaisesRegex(RuntimeError, "committed.*backup-"):
            self.install()
        self.assertEqual(g.pair(g.GREETER, g.POLKIT)[1], self.files)
        self.assertFalse(g.PENDING.exists())
