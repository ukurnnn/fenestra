"""Matugen palette regression tests and an opt-in real generator check."""
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

SHELL = Path(__file__).resolve().parents[1] / "shell"
SCRIPT = SHELL / "tools/matugen-palette.py"
spec = importlib.util.spec_from_file_location("matugen_palette", SCRIPT)
mat = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mat)
defaults = json.loads((SHELL / "matugen-colors.default.json").read_text())


def fixture(mode):
    # All needed role names, using distinguishable values.
    return {"colors": {name: {mode: {"color": f"#{i:06x}"}}
                       for i, name in enumerate(dict.fromkeys(names[0] for names in mat.ROLES.values()), 1)}}


class MatugenTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.config = self.root / "waypaper.ini"

    def test_selected_file_with_unicode_and_equals(self):
        folder = self.root / "Обои"
        folder.mkdir()
        image = folder / "test = blue.ppm"
        image.write_bytes(b"placeholder")
        self.config.write_text("[Settings]\nfolder = ~/Обои\nwallpaper = test = blue.ppm\n")
        self.assertEqual(mat.wallpaper_path(self.config, self.root), image)
        self.config.write_text("[Settings]\nwallpaper = ~/not-found.png\n")
        with self.assertRaises(FileNotFoundError):
            mat.wallpaper_path(self.config, self.root)

    def test_role_mapping_and_legacy_schema(self):
        for mode in ("dark", "light"):
            data = fixture(mode)
            p = mat.convert_palette(data, mode, defaults)
            self.assertEqual(p["accent"], data["colors"]["primary"][mode]["color"])
            self.assertEqual(p["materialOnPrimary"], data["colors"]["on_primary"][mode]["color"])
            old = {"colors": {mode: {k: v[mode]["color"] for k, v in data["colors"].items()}}}
            self.assertEqual(mat.convert_palette(old, mode, defaults), p)
            del data["colors"]["primary"]
            with self.assertRaises(ValueError):
                mat.convert_palette(data, mode, defaults)

    def test_failed_selection_does_not_replace_palette(self):
        out = self.root / "config"
        out.mkdir()
        target = out / "matugen-colors.json"
        target.write_text('{"accent":"#abcdef"}')
        self.config.write_text("[Settings]\nwallpaper = /nonexistent.png\n")
        p = subprocess.run([sys.executable, str(SCRIPT), "--wallpaper", "--config-dir", str(out),
                            "--waypaper-config", str(self.config)], capture_output=True, text=True)
        self.assertEqual(p.returncode, 2, p.stderr)
        self.assertEqual(target.read_text(), '{"accent":"#abcdef"}')

    @unittest.skipUnless(shutil.which("matugen"), "Matugen not installed")
    def test_real_wallpaper_dark_and_light(self):
        image = self.root / "blue gradient.ppm"
        pixels = bytes([20, 84, 191]) * (64 * 64)
        image.write_bytes(b"P6\n64 64\n255\n" + pixels)
        self.config.write_text(f"[Settings]\nwallpaper = {image}\n")
        palettes = {}
        for mode in ("dark", "light"):
            out = self.root / mode
            p = subprocess.run([sys.executable, str(SCRIPT), "--wallpaper", "--mode", mode,
                                "--config-dir", str(out), "--waypaper-config", str(self.config)],
                               capture_output=True, text=True, timeout=40)
            self.assertEqual(p.returncode, 0, p.stderr)
            palettes[mode] = json.loads((out / "matugen-colors.json").read_text())
            self.assertEqual((out / ".last-wallpaper-path").read_text(), str(image))
            self.assertTrue(all(mat.HEX.fullmatch(v) for v in palettes[mode].values()))
        self.assertNotEqual(palettes["dark"]["bg"], palettes["light"]["bg"])
        self.assertEqual(palettes["dark"]["sourceColor"], palettes["light"]["sourceColor"])
        self.assertEqual(palettes["dark"]["sourceColor"], "#1454bf")

    @unittest.skipUnless(shutil.which("matugen") and shutil.which("qs") and
                         __import__("os").environ.get("FENESTRA_TEST_IPC") == "1",
                         "requires Matugen and isolated Wayland/Quickshell")
    def test_control_center_wallpaper_modes(self):
        self.run_ui_fixture("matugen-controls.qml", "MATUGEN_OK light", "MATUGEN_FAIL")

    @unittest.skipUnless(shutil.which("matugen") and shutil.which("qs") and
                         __import__("os").environ.get("FENESTRA_TEST_IPC") == "1",
                         "requires Matugen and isolated Wayland/Quickshell")
    def test_unified_color_mode(self):
        self.run_ui_fixture("color-mode.qml", "COLOR_MODE_ALL_OK 28", "COLOR_MODE_FAIL")

    def run_ui_fixture(self, fixture_name, success, failure):
        import os
        from qml_fixture import stage_fixture
        home = self.root / "home"
        config = home / ".config"
        shell = shutil.copytree(SHELL, config / "quickshell")
        fixture = stage_fixture(shell, fixture_name)
        waypaper = config / "waypaper"
        waypaper.mkdir()
        image = home / "blue gradient.ppm"
        image.write_bytes(b"P6\n64 64\n255\n" + bytes([20, 84, 191]) * (64 * 64))
        (waypaper / "config.ini").write_text(f"[Settings]\nwallpaper = {image}\n")
        env = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(config),
                   XDG_CACHE_HOME=str(home / ".cache"), XDG_STATE_HOME=str(home / ".state"),
                   XDG_DATA_HOME=str(home / ".local/share"), FENESTRA_NIRI_GLASS="0")
        proc = subprocess.run(["qs", "-p", str(fixture)], env=env, cwd=home, capture_output=True,
                              text=True, timeout=55)
        log = proc.stdout + proc.stderr
        self.assertEqual(proc.returncode, 0, log)
        self.assertNotIn(failure, log)
        self.assertIn(success, log)

    def test_legacy_named_scheme_migration(self):
        spec = importlib.util.spec_from_file_location("backup", SHELL / "tools/settings-backup.py")
        backup = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(backup)
        defaults = json.loads((SHELL / "color-presets.default.json").read_text())
        for old, family, mode in (("catppuccin-latte", "catppuccin", "light"),
                                  ("catppuccin-mocha", "catppuccin", "dark"),
                                  ("solarized-light", "solarized", "light"),
                                  ("nord-light", "nord", "light"),
                                  ("rose-pine-dawn", "rose-pine", "light"),
                                  ("gruvbox-light", "gruvbox", "light"),
                                  ("peach-light", "peach", "light"),
                                  ("stone-trio", "stone-trio", "dark")):
            p = backup.sanitize("color-presets.json", {"active": old, "wallpaperMode": "dark"}, defaults)
            self.assertEqual((p["active"], p["colorMode"]), (family, mode))
        p = backup.sanitize("color-presets.json", {"active": "kanagawa", "colorMode": "light"}, defaults)
        self.assertEqual((p["active"], p["colorMode"]), ("kanagawa", "light"))

    def test_color_profile_keeps_material_roles(self):
        spec = importlib.util.spec_from_file_location("backup", SHELL / "tools/settings-backup.py")
        backup = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(backup)
        p = mat.convert_palette(fixture("dark"), "dark", defaults)
        self.assertEqual(backup.sanitize("matugen-colors.json", p, defaults), p)
