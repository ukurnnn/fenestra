"""Clipboard fixtures never invoke cliphist or access user state."""
import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "clipboard", Path(__file__).resolve().parents[1] / "shell/tools/clipboard.py")
clipboard = importlib.util.module_from_spec(spec)
spec.loader.exec_module(clipboard)


class ClipboardTest(unittest.TestCase):
    def setUp(self):
        env = patch.dict(clipboard.os.environ, FENESTRA_CLIPBOARD_DAYS="")
        env.start()
        self.addCleanup(env.stop)
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name) / "pins.json"
        mock = patch.object(clipboard.subprocess, "run")
        self.addCleanup(mock.stop)
        self.run = mock.start()

    def test_expire_only_seen_unpinned(self):
        clipboard.os.environ["FENESTRA_CLIPBOARD_DAYS"] = "2"
        self.run.return_value.stdout = b"1\ta\n2\tb\n"
        with patch.object(clipboard.time, "time", return_value=100):
            clipboard.history(self.path, "toggle", "1")
        self.run.return_value.stdout += b"3\tc\n"
        with patch.object(clipboard.time, "time", return_value=172900):
            kept = clipboard.history(self.path, "expire")
        self.assertEqual([row["id"] for row in kept], ["1", "3"])
        self.assertEqual(self.path.with_name("clipboard-seen.json").stat().st_mode & 0o777, 0o600)

    def test_mask_and_validate(self):
        self.run.return_value.stdout = (
            b"1\tpassword=example\n2\t123456\n3;bad\tunsafe\n4\tok\n")
        rows = clipboard.history(self.path)
        self.assertEqual([row["text"] for row in rows], ["", "", "ok"])
        self.assertTrue(rows[0]["hidden"])
        self.assertFalse(self.path.exists())

    def test_keep_pinned_beyond_limit(self):
        self.run.return_value.stdout = "".join(
            f"{i}\tvalue-{i}\n" for i in range(110)).encode()
        clipboard.history(self.path, "toggle", "109")
        self.assertNotIn("value", self.path.read_text())
        self.assertEqual(self.path.stat().st_mode & 0o777, 0o600)
        rows = clipboard.history(self.path)
        self.assertEqual(len(rows), 101)
        self.assertEqual(rows[0]["id"], "109")
        rows = clipboard.history(self.path, "trim")
        self.assertEqual(len(rows), 51)
        self.assertTrue(rows[0]["pinned"])
        self.assertEqual(rows[-1]["id"], "49")
        self.assertEqual(clipboard.history(self.path, "wipe"), [])
        self.assertEqual(self.path.read_text(), "[]")


if __name__ == "__main__":
    unittest.main()
