"""Tests for shell/tools/first-run.py."""
import importlib.util
import json
import os
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", "shell"))


def _load(name, rel):
    spec = importlib.util.spec_from_file_location(name, os.path.join(REPO, rel))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


fr = _load("first_run", "tools/first-run.py")
sb = _load("settings_backup", "tools/settings-backup.py")


def scripted(*answers):
    it = iter(answers)

    def fake_input(_prompt):
        try:
            return next(it)
        except StopIteration:
            raise EOFError
    return fake_input


class FirstRunTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.config = os.path.join(self.tmp.name, "quickshell")
        self.lines = []

    def out(self, msg):
        self.lines.append(msg)

    def read(self, name):
        with open(os.path.join(self.config, name), encoding="utf-8") as f:
            return json.load(f)

    def test_answers_are_written_and_sanitized(self):
        code = fr.run(self.config, REPO, input_fn=scripted("classic", "monolithic", "yes", "left", "right"), out=self.out)
        self.assertEqual(code, 0)
        self.assertEqual(self.read("ui-style.json")["uiStyle"], "classic")
        self.assertEqual(self.read("ui-style.json")["uiStyleVersion"], sb.UI_STYLE_VERSION)
        self.assertEqual(self.read("bar-config.json")["style"], "monolithic")
        self.assertEqual(self.read("bar-config.json")["position"], "right")
        self.assertEqual(self.read("bar-config.json")["configVersion"], sb.BAR_CONFIG_VERSION)
        dock = self.read("dock-config.json")
        self.assertTrue(dock["enabled"])
        self.assertEqual(dock["position"], "left")

    def test_empty_answers_use_defaults(self):
        code = fr.run(self.config, REPO, input_fn=scripted("", "", "", ""), out=self.out)
        self.assertEqual(code, 0)
        self.assertEqual(self.read("ui-style.json")["uiStyle"], "glass")
        self.assertEqual(self.read("bar-config.json")["style"], "islands")
        self.assertFalse(self.read("dock-config.json")["enabled"])

    def test_eof_uses_defaults(self):
        code = fr.run(self.config, REPO, input_fn=scripted(), out=self.out)
        self.assertEqual(code, 0)
        self.assertEqual(self.read("bar-config.json")["style"], "islands")

    def test_invalid_answer_is_asked_again(self):
        code = fr.run(self.config, REPO,
                      input_fn=scripted("neon", "glass", "dynamic", "no"), out=self.out)
        self.assertEqual(code, 0)
        self.assertEqual(self.read("bar-config.json")["style"], "dynamic")
        self.assertTrue(any("Нужно одно из" in line for line in self.lines))

    def test_dock_disabled_skips_edge_question(self):
        # With no dock, the fourth answer selects the bar edge.
        code = fr.run(self.config, REPO, input_fn=scripted("glass", "full", "no", "bottom"), out=self.out)
        self.assertEqual(code, 0)
        self.assertFalse(self.read("dock-config.json")["enabled"])
        self.assertEqual(self.read("bar-config.json")["position"], "bottom")

    def test_refuses_to_overwrite_without_force(self):
        os.makedirs(self.config)
        with open(os.path.join(self.config, "bar-config.json"), "w", encoding="utf-8") as f:
            json.dump({"style": "full"}, f)
        code = fr.run(self.config, REPO, input_fn=scripted("classic", "islands", "no"), out=self.out)
        self.assertEqual(code, 3)
        with open(os.path.join(self.config, "bar-config.json"), encoding="utf-8") as f:
            self.assertEqual(json.load(f)["style"], "full")

    def test_force_overwrites(self):
        os.makedirs(self.config)
        with open(os.path.join(self.config, "bar-config.json"), "w", encoding="utf-8") as f:
            json.dump({"style": "full"}, f)
        code = fr.run(self.config, REPO, force=True,
                      input_fn=scripted("classic", "islands", "no"), out=self.out)
        self.assertEqual(code, 0)
        self.assertEqual(self.read("bar-config.json")["style"], "islands")


if __name__ == "__main__":
    import unittest as _u
    _u.main()
