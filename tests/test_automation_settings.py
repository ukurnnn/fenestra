import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1] / "shell"


def module(name, filename):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / filename)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


store = module("automation_store", "automation_settings.py")
backup = module("automation_backup", "settings-backup.py")


def row(**kw):
    return dict(dict(id="r1", enabled=True, trigger="time", value="22:00-07:00", action="classic"), **kw)


def config(*rules, enabled=True):
    return {"version": 1, "enabled": enabled, "rules": list(rules)}


class AutomationStoreTests(unittest.TestCase):
    def test_bounds_and_allowlist(self):
        self.assertTrue(store.valid(config(row())))
        for change in (dict(action="run"), dict(trigger="command"), dict(value="03:10-03:10"),
                       dict(value="22:00-33:00"), dict(value=" x ", trigger="app"), dict(enabled=1),
                       dict(id="../elsewhere"), dict(command="ignored?"), dict(action=[]),
                       dict(value="x"*129, trigger="workspace"), dict(value="x\0", trigger="monitor")):
            with self.subTest(change=change):
                self.assertFalse(store.valid(config(row(**change))))
        self.assertFalse(store.valid(config(row(), row(id="r2"))))
        self.assertFalse(store.valid(config(row(), row(action="dnd"))))
        self.assertFalse(store.valid(config(*[row(id=str(i), trigger="app", value=str(i)) for i in range(17)])))
        self.assertFalse(store.valid(dict(config(), version=True)))
        self.assertFalse(store.valid(dict(config(), enabled="yes")))
        self.assertTrue(store.valid(config(row(trigger="app", value="中🧊"))))

    def test_save_optimistically_not_on_corruption_or_stale_editor(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); prefs = root / "automation.json"
            a, b = config(row()), config(row(action="dnd"))
            self.assertEqual(store.read(root), store.DEFAULT)
            self.assertEqual(store.write(root, store.DEFAULT, a), "")
            pre = prefs.read_bytes()
            self.assertEqual(prefs.stat().st_mode & 0o777, 0o600)
            self.assertEqual(store.write(root, store.DEFAULT, b), "stale")
            self.assertEqual(prefs.read_bytes(), pre)
            self.assertEqual(store.write(root, a, b), "")
            prefs.write_text("invalid")
            with self.assertRaises(ValueError):
                store.write(root, b, a)
            self.assertEqual(prefs.read_text(), "invalid")
            self.assertEqual(store.write(root, a, config(row(action="launch"))), "invalid")

    def test_nonregular_and_large_files_are_not_read_or_written(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); prefs = root / "automation.json"
            other = root / "other"; other.write_text("original")
            prefs.symlink_to(other)
            with self.assertRaises(OSError):
                store.write(root, store.DEFAULT, config(row()))
            self.assertEqual(other.read_text(), "original")
            prefs.unlink(); os.mkfifo(prefs)
            with self.assertRaises(ValueError):
                store.read(root)
            prefs.unlink(); prefs.write_bytes(b" "*store.MAX_BYTES+b"!")
            with self.assertRaises(ValueError):
                store.read(root)

    def test_full_backup_reinstates_rules_but_requires_fresh_opt_in(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); src, dst = root / "src", root / "dst"
            src.mkdir(); dst.mkdir()
            self.assertEqual(store.write(src, store.DEFAULT, config(row())), "")
            payload = backup.build_payload(src, str(ROOT))
            self.assertNotIn("automation.json", backup.build_payload(src, str(ROOT), True)["files"])
            self.assertEqual(payload["files"]["automation.json"], config(row()))
            path = root / "backup.json"; path.write_text(json.dumps(payload))
            backup.cmd_import(str(path), str(dst), str(ROOT))
            self.assertEqual(store.read(dst), config(row(), enabled=False))
            self.assertEqual(backup.sanitize("automation.json", config(row(action="run")), {}), store.DEFAULT)
