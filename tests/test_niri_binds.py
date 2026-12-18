"""Tests for shell/tools/niri-binds.py. The commands must exist in docs/IPC.md."""
import importlib.util
import os
import re
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, ".."))

spec = importlib.util.spec_from_file_location(
    "niri_binds", os.path.join(REPO, "shell", "tools", "niri-binds.py"))
nb = importlib.util.module_from_spec(spec)
spec.loader.exec_module(nb)


class NiriBindsTests(unittest.TestCase):
    def test_every_bind_points_at_a_documented_ipc_function(self):
        with open(os.path.join(REPO, "docs", "IPC.md"), encoding="utf-8") as f:
            doc = f.read()
        for _key, target, func, _args in nb.BINDS:
            # a table row names the target in backticks and lists functions as name(...)
            row = re.search(r"^\| `%s` \|(.*)$" % re.escape(target), doc, re.M)
            self.assertIsNotNone(row, "target not documented: " + target)
            self.assertIn(func + "(", row.group(1), "function not documented: %s.%s" % (target, func))

    def test_block_structure(self):
        text = nb.render()
        self.assertTrue(text.startswith("binds {\n"))
        self.assertTrue(text.endswith("}\n"))
        self.assertIn('Mod+Space', text)
        self.assertIn('spawn "qs" "ipc" "call" "launcher" "toggle";', text)

    def test_mod_replacement(self):
        text = nb.render("Super")
        self.assertIn("Super+Space", text)
        self.assertNotIn("Mod+", text)
        # Print has no modifier and must stay as it is.
        self.assertIn("    Print ", text)

    def test_keys_are_aligned(self):
        lines = [l for l in nb.render().splitlines() if l.startswith("    ")]
        columns = {l.index("{") for l in lines}
        self.assertEqual(len(columns), 1)

    def test_quotes_are_escaped(self):
        self.assertEqual(nb.kdl_quote('a"b\\c'), '"a\\"b\\\\c"')


if __name__ == "__main__":
    import unittest as _u
    _u.main()
