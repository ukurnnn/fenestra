"""Private, synthetic-only fixtures for Fenestra's optional clipboard workflow."""
import base64
import importlib.util
from io import BytesIO
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

HELPER = Path(__file__).resolve().parents[1] / "shell/tools/clipboard.py"
spec = importlib.util.spec_from_file_location("fenestra_clipboard", HELPER)
clip = importlib.util.module_from_spec(spec)
spec.loader.exec_module(clip)


class PrivacyTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = Path(tmp.name) / "pins.json"
        self.env = patch.dict(os.environ, {"CLIPBOARD_STATE": "data", "FENESTRA_CLIPBOARD_DAYS": "7"})
        self.env.start()
        self.addCleanup(self.env.stop)

    def test_ingestion_filters_before_invoking_store(self):
        with patch.object(clip.subprocess, "run") as run:
            for data in [b"123456", b"prefix " * 200 + b"api_key=synthetic",
                         b"BM token=still-text", b"\0not an image", b"x" * (clip.MAX_TEXT + 1)]:
                self.assertFalse(clip.collect(BytesIO(data)))
            with patch.dict(os.environ, CLIPBOARD_STATE="sensitive"):
                self.assertFalse(clip.collect(None))  # never even read the payload
            run.assert_not_called()
            self.assertTrue(clip.collect(BytesIO(b"ordinary synthetic note")))
            run.assert_called_once_with(["cliphist", "store"], input=b"ordinary synthetic note", check=True)

    def test_pin_identity_migration_and_hidden(self):
        rows = {"8": "same truncated preview", "3": "same truncated preview", "4": "ordinary", "6": "987654"}
        self.path.write_text(json.dumps([clip.fingerprint("8", rows["8"]), clip.fingerprint("4", rows["4"]), "hidden-6"]))
        with patch.object(clip, "listing", return_value=rows):
            self.assertEqual([r["id"] for r in clip.history(self.path) if r["pinned"]], ["4"])
            result = clip.history(self.path, "toggle", "8")
            self.assertEqual([r["id"] for r in result if r["pinned"]], ["8", "4"])
            clip.history(self.path, "toggle", "6")
            self.assertNotIn("hidden-", self.path.read_text())
            self.assertNotIn("987654", self.path.with_name("clipboard-seen.json").read_text())
            rows["8"] = "recycled id"
            self.assertFalse(next(r for r in clip.history(self.path) if r["id"] == "8")["pinned"])

    def test_expire_requires_content_continuity(self):
        seen = self.path.with_name("clipboard-seen.json")
        seen.write_text(json.dumps({"1": 10}))  # ID-only legacy clock is not trusted
        rows = {"1": "old text", "2": "unchanged", "3": "123456"}
        with patch.object(clip, "listing", side_effect=lambda: dict(rows)), patch.object(clip.subprocess, "run") as run:
            with patch.object(clip.time, "time", return_value=100):
                clip.history(self.path)
            rows["1"] = "different text with reused ID"
            with patch.object(clip.time, "time", return_value=100 + 7 * 86400):
                self.assertEqual([r["id"] for r in clip.history(self.path, "expire")], ["1", "3"])
            run.assert_called_once_with(["cliphist", "delete"], input=b"2\t\n", check=True)

    def test_explicit_forget_concealed_only(self):
        with patch.object(clip, "listing", return_value={"2": "ordinary", "8": "123456"}), patch.object(clip.subprocess, "run") as run:
            self.assertEqual([r["id"] for r in clip.history(self.path, "forget-hidden")], ["2"])
            run.assert_called_once_with(["cliphist", "delete"], input=b"8\t\n", check=True)

    def test_thumbnail_invalid_id_and_non_image_do_not_decode(self):
        with patch.object(clip, "listing", return_value={"2": "text"}), patch.object(clip.subprocess, "Popen") as popen:
            self.assertEqual(clip.thumbnail("2"), "")
            self.assertEqual(clip.thumbnail("not-an-id"), "")
            popen.assert_not_called()


@unittest.skipUnless(shutil.which("cliphist") and importlib.util.find_spec("PIL"), "requires cliphist and Pillow")
class IsolatedCliphistTest(unittest.TestCase):
    def test_real_private_database_and_thumbnail(self):
        from PIL import Image, PngImagePlugin
        with tempfile.TemporaryDirectory() as tmp:
            env = dict(PATH=os.defpath, HOME=tmp, XDG_CONFIG_HOME=tmp + "/config", XDG_CACHE_HOME=tmp + "/cache",
                       XDG_STATE_HOME=tmp + "/state", XDG_DATA_HOME=tmp + "/data", CLIPBOARD_STATE="data")
            def helper(*args, data=b"", override=None):
                out = subprocess.run([sys.executable, "-B", str(HELPER), *args], input=data, capture_output=True,
                                     check=True, env=dict(env, **(override or {})), cwd=tmp, timeout=5)
                return json.loads(out.stdout) if out.stdout else None

            helper("store", data=b"two-step test")
            helper("store", data=b"synthetic note", override={"CLIPBOARD_STATE": "sensitive"})
            helper("store", data=b"prefix " * 100 + b"token=fixture-only")
            source = BytesIO()
            tags = PngImagePlugin.PngInfo()
            tags.add_text("Description", "do not preserve")
            Image.new("RGB", (410, 140), "orange").save(source, format="PNG", pnginfo=tags)
            helper("store", data=source.getvalue())
            rows = helper("list")
            self.assertEqual([r["kind"] for r in rows], ["image", "text"])
            self.assertEqual(rows[1]["text"], "two-step test")
            self.assertEqual(rows[0]["dimensions"], "410×140")
            uri = helper("thumbnail", rows[0]["id"])
            self.assertTrue(uri.startswith("data:image/png;base64,"))
            with Image.open(BytesIO(base64.b64decode(uri.partition(",")[2]))) as thumb:
                self.assertEqual(thumb.width, 192)
                self.assertLessEqual(thumb.height, 96)
                self.assertNotIn("Description", thumb.info)
            # Merely opening the history must not create another copy of an image.
            self.assertFalse(list(Path(tmp).rglob("*.png")))
            self.assertTrue(helper("toggle", rows[0]["id"])[0]["pinned"])
            self.assertEqual(helper("wipe"), [])


if __name__ == "__main__":
    unittest.main()
