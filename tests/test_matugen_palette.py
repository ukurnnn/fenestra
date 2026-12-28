"""Matugen palette regression tests and an opt-in real generator check."""
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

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

    def test_live_output_overrides_stale_waypaper(self):
        green = self.root / "stale green.ppm"
        peach = self.root / "real peach.ppm"
        green.write_bytes(b"old")
        peach.write_bytes(b"new")
        self.config.write_text(f"[Settings]\nwallpaper = {green}\n")
        live = {"": [{"name": "DP-3", "displaying": {"image": str(peach)}},
                     {"name": "HDMI-A-1", "displaying": {"image": str(green)}}]}
        args = __import__("argparse").Namespace(output="DP-3", waypaper_only=False,
                                                 waypaper_config=self.config)
        with patch.object(
            mat.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, json.dumps(live), "")
        ):
            self.assertEqual(mat.resolve_wallpaper(args), (peach, "awww"))
            args.output = "HDMI-A-1"
            self.assertEqual(mat.resolve_wallpaper(args), (green, "awww"))
            args.output = ""
            with self.assertRaises(FileNotFoundError):
                mat.resolve_wallpaper(args)
            args.output = "DP-3"
            peach.unlink()
            with self.assertRaises(FileNotFoundError):
                mat.resolve_wallpaper(args)  # never silently revert to stale green
        args.waypaper_only = True
        self.assertEqual(mat.resolve_wallpaper(args), (green, "waypaper"))

    def test_missing_awww_falls_back_to_swww_without_retries(self):
        image = self.root / "wallpaper.png"
        image.touch()
        reply = subprocess.CompletedProcess([], 0, f"DP-3: 1920x1080, currently displaying: image: {image}", "")
        with patch.object(mat.subprocess, "run", side_effect=[FileNotFoundError(), reply]) as run:
            self.assertEqual(mat.query_live_wallpaper("DP-3"), (image.resolve(), "swww"))
            self.assertEqual([call.args[0][0] for call in run.call_args_list], ["awww", "swww"])

    def test_settings_probe_matches_cli_and_never_writes(self):
        image = self.root / "current image.png"
        image.write_bytes(b"sample")
        args = ["--wallpaper", "--probe", "--mode", "light", "--config-dir", str(self.root),
                "--output", "DP-3", "--waypaper-config", str(self.config)]
        # Reordering the two flags exercises the regular CLI parser.
        regular = mat.parse_args(["--probe", "--wallpaper", *args[2:]])
        self.assertEqual(vars(mat.parse_args(args)), vars(regular))
        palette = self.root / "matugen-colors.json"
        palette.write_text("{}")
        marker = self.root / ".last-wallpaper-source.json"
        marker.write_text(json.dumps({"source": mat.wallpaper_identity(image, "awww", regular),
                                      "palette_sha256": mat.palette_digest(palette)}))
        with patch.object(sys, "argv", [str(SCRIPT), *args]), patch.object(
            mat, "query_live_wallpaper", return_value=(image, "awww")
        ) as query, patch.object(mat, "atomic_write") as write:
            self.assertEqual(mat.main(), 0)
            query.assert_called_once_with("DP-3")
            image.write_bytes(b"new image")
            self.assertEqual(mat.main(), 10)
            write.assert_not_called()

    def test_legacy_query_parsing(self):
        text = ": DP-3: 1920x1080, scale: 1, currently displaying: image: /tmp/Обои с пробелами.png"
        self.assertEqual(mat.parse_wallpaper_query(text), [("DP-3", "image", "/tmp/Обои с пробелами.png")])
        self.assertEqual(mat.parse_wallpaper_query("HDMI-A-1: 1920x1080, currently displaying: color: 000000"),
                         [("HDMI-A-1", "color", "000000")])

    @unittest.skipUnless(shutil.which("matugen"), "Matugen not installed")
    def test_probe_identifies_wallpaper_change_without_regenerating(self):
        image = self.root / "wallpaper.ppm"
        image.write_bytes(b"P6\n32 32\n255\n" + bytes([20, 84, 191]) * (32 * 32))
        self.config.write_text(f"[Settings]\nwallpaper = {image}\n")
        out = self.root / "config"
        cmd = [sys.executable, str(SCRIPT), "--wallpaper", "--waypaper-only", "--mode", "light",
               "--config-dir", str(out), "--waypaper-config", str(self.config)]
        def run(*extra):
            return subprocess.run(cmd + list(extra), capture_output=True, text=True, timeout=40)
        self.assertEqual(run("--probe").returncode, 10)
        self.assertEqual(run().returncode, 0)
        self.assertEqual(run("--probe").returncode, 0)
        palette = out / "matugen-colors.json"
        old = palette.read_bytes()
        image.write_bytes(b"P6\n32 32\n255\n" + bytes([242, 145, 91]) * (32 * 32))
        self.assertEqual(run("--probe").returncode, 10)
        self.assertEqual(palette.read_bytes(), old)
        self.assertEqual(run().returncode, 0)
        self.assertNotEqual(palette.read_bytes(), old)
        self.assertEqual(run("--probe").returncode, 0)
        # Another app's template should not permanently override automatic colors.
        palette.write_text('{"accent":"#00ff00"}')
        self.assertEqual(run("--probe").returncode, 10)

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
                            "--waypaper-config", str(self.config), "--waypaper-only"], capture_output=True, text=True)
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
                                "--config-dir", str(out), "--waypaper-config", str(self.config), "--waypaper-only"],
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

    @unittest.skipUnless(shutil.which("matugen") and shutil.which("qs") and
                         (importlib.util.find_spec("PIL") or shutil.which("ffmpeg")) and
                         __import__("os").environ.get("FENESTRA_TEST_IPC") == "1",
                         "requires a thumbnail decoder, Matugen and isolated Wayland/Quickshell")
    def test_control_center_muted_wallpaper_modes(self):
        row = bytes.fromhex("ece2d9") * 99 + bytes.fromhex("00d918")
        self.run_ui_fixture("matugen-controls.qml", "MATUGEN_OK light", "MATUGEN_FAIL",
                            b"P6\n100 100\n255\n" + row * 100, "#ece2d9")

    def run_ui_fixture(self, fixture_name, success, failure, pixels=None, seed="#1454bf"):
        import os
        from qml_fixture import stage_fixture
        home = self.root / "home"
        config = home / ".config"
        shell = shutil.copytree(SHELL, config / "quickshell")
        fixture = stage_fixture(shell, fixture_name)
        waypaper = config / "waypaper"
        waypaper.mkdir()
        image = home / "wallpaper.ppm"
        image.write_bytes(pixels or b"P6\n64 64\n255\n" + bytes([20, 84, 191]) * (64 * 64))
        (waypaper / "config.ini").write_text(f"[Settings]\nwallpaper = {image}\n")
        env = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(config),
                   XDG_CACHE_HOME=str(home / ".cache"), XDG_STATE_HOME=str(home / ".state"),
                   XDG_DATA_HOME=str(home / ".local/share"), FENESTRA_NIRI_GLASS="0",
                   FENESTRA_TEST_SOURCE_COLOR=seed)
        proc = subprocess.run(["qs", "-p", str(fixture)], env=env, cwd=home, capture_output=True,
                              text=True, timeout=55)
        log = proc.stdout + proc.stderr
        self.assertEqual(proc.returncode, 0, log)
        self.assertNotIn(failure, log)
        self.assertIn(success, log)

    @unittest.skipUnless(shutil.which("matugen") and shutil.which("qs") and shutil.which("niri") and
                         __import__("os").environ.get("FENESTRA_TEST_IPC") == "1",
                         "requires Matugen and isolated Niri")
    def test_live_wallpaper_refresh_and_named_scheme_isolation(self):
        import os
        import time
        from qml_fixture import stage_fixture
        home = self.root / "follow-home"
        config = home / ".config"
        shell = shutil.copytree(SHELL, config / "quickshell")
        entry = stage_fixture(shell, "wallpaper-follow.qml")
        waypaper = config / "waypaper"
        waypaper.mkdir()
        def image(name, rgb):
            path = home / name
            path.write_bytes(b"P6\n32 32\n255\n" + bytes(rgb) * (32 * 32))
            return path
        green = image("stale green.ppm", (80, 145, 0))
        peach = image("actual peach.ppm", (242, 146, 91))
        blue = image("new blue.ppm", (20, 84, 191))
        (waypaper / "config.ini").write_text(f"[Settings]\nwallpaper = {green}\n")
        outputs = json.loads(subprocess.check_output(["niri", "msg", "--json", "outputs"], text=True))
        output = next(iter(outputs))
        state = home / "daemon-state.json"
        def set_live(path):
            tmp = state.with_suffix(".tmp")
            tmp.write_text(json.dumps({"": [{"name": output, "displaying": {"image": str(path)}}]}))
            tmp.replace(state)
        set_live(peach)
        tools = home / "bin"
        tools.mkdir()
        daemon = tools / "awww"
        daemon.write_text('#!/bin/sh\ncat "$FENESTRA_TEST_DAEMON_STATE"\n')
        daemon.chmod(0o755)
        env = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(config),
                   XDG_CACHE_HOME=str(home / ".cache"), XDG_STATE_HOME=str(home / ".state"),
                   XDG_DATA_HOME=str(home / ".local/share"), FENESTRA_NIRI_GLASS="0",
                   PATH=str(tools) + os.pathsep + os.environ["PATH"], FENESTRA_TEST_DAEMON_STATE=str(state))
        log = home / "follow.log"
        with log.open("w") as stream:
            proc = subprocess.Popen(["qs", "-p", str(entry)], env=env, cwd=home, stdout=stream, stderr=stream)
            try:
                deadline = time.monotonic() + 35
                changed = switched = False
                while proc.poll() is None and time.monotonic() < deadline:
                    data = log.read_text()
                    if "WALLPAPER_OK live-peach" in data and not changed:
                        set_live(blue)
                        changed = True
                    if "WALLPAPER_OK named-nord" in data and not switched:
                        set_live(peach)
                        switched = True
                    time.sleep(.1)
                self.assertEqual(proc.poll(), 0, log.read_text())
                self.assertIn("WALLPAPER_ALL_OK", log.read_text())
                self.assertNotIn("WALLPAPER_FAIL", log.read_text())
            finally:
                if proc.poll() is None:
                    proc.terminate()
                    proc.wait(timeout=5)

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
