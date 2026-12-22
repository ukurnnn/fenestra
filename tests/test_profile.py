"""Tests for shell/tools/profile.py (save / apply / list)."""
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


profile = _load("profile", "tools/profile.py")


class ProfileTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.config = os.path.join(self.tmp.name, "quickshell")
        os.makedirs(self.config)

    def write_config(self, name, obj):
        with open(os.path.join(self.config, name), "w", encoding="utf-8") as f:
            json.dump(obj, f)

    def read_config(self, name):
        with open(os.path.join(self.config, name), encoding="utf-8") as f:
            return json.load(f)

    def test_restore_bar_uses_the_same_legacy_migrations_as_live_load(self):
        for version in (2, 3, 6):
            with self.subTest(version=version):
                self.write_config("bar-config.json", {"configVersion": version, "moduleOrder": {
                    "left": ["workspaces", "mpris"], "center": ["clock"], "right": ["sysmon", "power"],
                }})
                profile.save(self.config, REPO, "layout")
                self.write_config("bar-config.json", {})
                profile.apply(self.config, REPO, "layout")
                restored = self.read_config("bar-config.json")
                self.assertEqual(restored["configVersion"], profile.sb.BAR_CONFIG_VERSION)
                expected_left = ["workspaces", "window", "mpris"] if version < 3 else ["workspaces", "mpris"]
                expected_right = ["sysmon", "updates", "power"] if version < 4 else ["sysmon", "power"]
                self.assertEqual(restored["moduleOrder"]["left"], expected_left)
                self.assertEqual(restored["moduleOrder"]["right"], expected_right)

    def test_theme_round_trip_is_limited_to_appearance(self):
        self.write_config("font-config.json", {"family": "Hack Nerd Font", "scale": 1.25})
        self.write_config("matugen-colors.json", {"bg": "#0a1835", "accent": "invalid"})
        self.write_config("ui-style.json", {"uiStyle": "glass", "glassAdaptive": False})
        self.write_config("dock-config.json", {"iconSize": 47})
        payload = profile.sb.build_payload(self.config, REPO, theme_only=True)
        files = payload["files"]
        self.assertEqual(set(files), {"ui-style.json", "font-config.json",
                                      "matugen-colors.json", "color-presets.json"})
        self.assertNotEqual(files["matugen-colors.json"]["accent"], "invalid")
        files["dock-config.json"] = {"iconSize": 36}
        files["wallpaper.json"] = {"path": "ignored"}
        self.write_config("theme.json", payload)
        self.write_config("font-config.json", {})
        self.write_config("matugen-colors.json", {})
        self.write_config("ui-style.json", {})
        profile.sb.cmd_import(os.path.join(self.config, "theme.json"), self.config, REPO, theme_only=True)
        font = self.read_config("font-config.json")
        self.assertEqual((font["family"], font["scale"]), ("Hack Nerd Font", 1.25))
        self.assertEqual(self.read_config("matugen-colors.json")["bg"], "#0a1835")
        self.assertFalse(self.read_config("ui-style.json")["glassAdaptive"])
        self.assertEqual(self.read_config("dock-config.json"), {"iconSize": 47})
        self.assertFalse(os.path.exists(os.path.join(self.config, "wallpaper.json")))

    def test_theme_import_rejects_unrelated_backup(self):
        self.write_config("unrelated.json", {"app": "fenestra", "files": {"dock-config.json": {}}})
        with self.assertRaises(SystemExit) as cm:
            profile.sb.cmd_import(os.path.join(self.config, "unrelated.json"), self.config, REPO, theme_only=True)
        self.assertEqual(cm.exception.code, 4)

    def test_presets_are_reversible_and_keep_unrelated_settings(self):
        self.write_config("font-config.json", {"family": "Hack Nerd Font", "scale": 1.25})
        for name, changes in profile.PRESETS.items():
            previous = profile.preset(self.config, REPO, name)
            for filename, values in changes.items():
                for key, value in values.items():
                    self.assertEqual(self.read_config(filename)[key], value)
            self.assertEqual(self.read_config("font-config.json")["scale"], 1.25)
            profile.apply(self.config, REPO, previous)

    def test_name_validation(self):
        self.assertTrue(profile.valid_name("work"))
        self.assertTrue(profile.valid_name("movie-night_2"))
        for bad in ("", "Work", "../etc", "a/b", "x" * 33, ".hidden", "with space"):
            self.assertFalse(profile.valid_name(bad), bad)
        with self.assertRaises(ValueError):
            profile.profile_path(self.config, "../evil")

    def test_save_then_apply_restores_values(self):
        self.write_config("bar-config.json", {"style": "monolithic"})
        path = profile.save(self.config, REPO, "work")
        self.assertTrue(os.path.isfile(path))
        self.assertEqual(profile.names(self.config), ["work"])

        self.write_config("bar-config.json", {"style": "full"})  # change, then restore
        profile.apply(self.config, REPO, "work")
        self.assertEqual(self.read_config("bar-config.json")["style"], "monolithic")

    def test_saved_profile_is_a_fenestra_backup(self):
        path = profile.save(self.config, REPO, "work")
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        self.assertEqual(data["app"], "fenestra")
        self.assertIn("bar-config.json", data["files"])

    def test_apply_sanitizes_invalid_values(self):
        path = profile.profile_path(self.config, "bad")
        os.makedirs(os.path.dirname(path))
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"app": "fenestra", "version": 1,
                       "files": {"dock-config.json": {"iconSize": 9999, "position": "sideways"}}}, f)
        profile.apply(self.config, REPO, "bad")
        dock = self.read_config("dock-config.json")
        self.assertEqual(dock["iconSize"], 56)
        self.assertEqual(dock["position"], "bottom")

    def test_apply_missing_profile_raises(self):
        with self.assertRaises(FileNotFoundError):
            profile.apply(self.config, REPO, "nope")

    def test_apply_bad_file_exits_with_backup_error_code(self):
        path = profile.profile_path(self.config, "broken")
        os.makedirs(os.path.dirname(path))
        with open(path, "w", encoding="utf-8") as f:
            f.write("{not json")
        with self.assertRaises(SystemExit) as cm:
            profile.apply(self.config, REPO, "broken")
        self.assertEqual(cm.exception.code, 3)

    def test_list_is_sorted_and_skips_invalid_names(self):
        for n in ("zeta", "alpha"):
            profile.save(self.config, REPO, n)
        os.makedirs(os.path.join(self.config, "profiles"), exist_ok=True)
        open(os.path.join(self.config, "profiles", "Bad Name.json"), "w").close()
        self.assertEqual(profile.names(self.config), ["alpha", "zeta"])

    def test_names_empty_without_profiles_dir(self):
        self.assertEqual(profile.names(os.path.join(self.tmp.name, "none")), [])


if __name__ == "__main__":
    import unittest as _u
    _u.main()
