import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("files", Path(__file__).parents[1] / "shell/tools/launcher_files.py")
files = importlib.util.module_from_spec(spec)
spec.loader.exec_module(files)


class FileSearch(unittest.TestCase):
    def test_explicit_and_bounded(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            allowed = root / "Project"
            allowed.mkdir()
            foreign = root / "private"
            foreign.mkdir()
            outside = foreign / "match.txt"
            outside.touch()
            (allowed / "match link").symlink_to(outside)
            (allowed / "other").symlink_to(foreign)
            (allowed / ".match").touch()
            inside = allowed / "match\nnotes.TXT"
            inside.touch()
            self.assertFalse(files.directory("/"))
            self.assertFalse(files.directory(str(allowed / "other")))
            self.assertEqual(files.search([], "match"), [])
            self.assertEqual(files.search([str(allowed)], "match", 0), [])
            self.assertEqual(files.search([str(allowed)], "MATCH"), [str(inside)])
