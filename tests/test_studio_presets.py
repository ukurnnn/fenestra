import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

TOOLS = Path(__file__).resolve().parents[1] / "shell" / "tools"
sys.path.insert(0, str(TOOLS))
import studio_preset as studio
sys.path.pop(0)


class StudioPresetTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.tmp = Path(temp.name)
        env = patch.dict(os.environ, XDG_DATA_HOME=str(self.tmp / "data"))
        env.start()
        self.addCleanup(env.stop)
        self.obj = dict(kind=studio.KIND, version=1, style="glass", palette="nord",
                        font=studio.FONTS[0], scale=1.15)

    def test_roundtrip_all_styles_fixed_and_live(self):
        self.assertEqual(studio.main(["list"])["names"], [])
        for style in studio.STYLES:
            for i, palette in enumerate(studio.PALETTES):
                name = "Моя тема " + style + str(i)
                recipe = dict(self.obj, palette=palette, style=style)
                path = Path(studio.main(["save", name, json.dumps(recipe)])["path"])
                self.assertEqual(path.stat().st_mode & 0o777, 0o600)
                for op, arg in (("load", name), ("import", str(path))):
                    self.assertEqual(studio.main([op, arg])["preset"], recipe)
        self.assertEqual(len(studio.names()), 21)

    def test_catalog_uses_validated_summaries_and_keeps_unreadable_entries_visible(self):
        studio.store("Mine", self.obj)
        (studio.shelf() / ("Broken" + studio.SUFFIX)).write_text('{"kind":"not a look"}')
        result = studio.main(["list"])
        self.assertEqual(result["names"], ["Broken", "Mine"])
        self.assertEqual(result["entries"], [{"name":"Broken", "preset":None},
                                             {"name":"Mine", "preset":self.obj}])
        self.assertEqual(studio.main(["load", "Mine"])["preset"], self.obj)
        self.assertFalse((self.tmp / "config").exists())

    def test_name_cannot_rewrite_an_existing_preset_or_escape_shelf(self):
        path = studio.store("Mine", self.obj)
        before = path.read_bytes()
        with self.assertRaises(FileExistsError):
            studio.store("Mine", dict(self.obj, style="classic"))
        self.assertEqual(path.read_bytes(), before)
        for name in ("", "..", "../side", "/tmp/out", "a/b", "newline\n", ".hidden", "a" * 65):
            with self.subTest(name=name), self.assertRaises(ValueError):
                studio.store(name, self.obj)

    def test_bad_types_versions_unknown_fields_and_nonregular_input(self):
        for bad in (dict(version=True), dict(version=2), dict(kind="config"), dict(command="example"),
                    dict(style="other"), dict(font="other"), dict(scale=float('nan')), dict(scale=1.6),
                    dict(palette="unknown"), dict(scale=True)):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                studio.validated(dict(self.obj, **bad))
        large = self.tmp / "large.json"
        large.write_bytes(b' ' * (studio.MAX_BYTES + 1))
        with self.assertRaises(ValueError):
            studio.read_path(large)
        pipe = self.tmp / "pipe"
        os.mkfifo(pipe)
        with self.assertRaises(ValueError):
            studio.read_path(pipe)
        with self.assertRaises(ValueError):
            studio.main(["import", "relative.json"])
        link = self.tmp / "link.json"
        link.symlink_to(large)
        with self.assertRaises(OSError):
            studio.read_path(link)

    def test_cli_classifies_invalid_existing_and_missing_without_config_mutation(self):
        def cli(*args):
            return subprocess.run([sys.executable, "-B", str(TOOLS / "studio_preset.py"), *args],
                                  capture_output=True, timeout=3).returncode
        self.assertEqual(cli("save", "Test", json.dumps(self.obj)), 0)
        self.assertEqual(cli("save", "Test", json.dumps(self.obj)), 3)
        self.assertEqual(cli("save", "Other", "[]"), 2)
        self.assertEqual(cli("load", "Missing"), 4)
        self.assertFalse((self.tmp / "config").exists())
