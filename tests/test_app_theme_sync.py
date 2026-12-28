"""Exercise the actual CLI with a disposable HOME and no live applications."""
import json
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

SHELL = Path(__file__).resolve().parents[1] / "shell"
CLI = SHELL / "tools/app-theme-sync.py"
DEFAULT = json.loads((SHELL / "matugen-colors.default.json").read_text())


class AppThemeSyncTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.root = self.home / "config"
        self.palette = self.root / "quickshell/matugen-colors.json"
        self.palette.parent.mkdir(parents=True)
        self.palette.write_text(json.dumps(DEFAULT))
        self.env = dict(os.environ, HOME=tmp.name, XDG_CONFIG_HOME=str(self.root),
                        XDG_DATA_HOME=str(self.home / "data"), XDG_CACHE_HOME=str(self.home / "cache"),
                        XDG_STATE_HOME=str(self.home / "state"))

    def run_cli(self, *args, ok=True):
        proc = subprocess.run([sys.executable, "-I", "-B", "-S", str(CLI), *args], env=self.env,
                              capture_output=True, text=True, timeout=10)
        self.assertEqual(proc.returncode, 0 if ok else 2, (proc.stdout, proc.stderr))
        return json.loads(proc.stdout)

    def put(self, rel, data):
        path = self.root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        return path

    def test_list_preview_and_default_auto_are_read_only(self):
        before = sorted(self.root.rglob("*"))
        result = self.run_cli("list")
        self.assertEqual({x["id"] for x in result["targets"]}, {"kitty", "gtk3", "gtk4", "neovim", "chromium", "firefox", "alacritty"})
        self.assertTrue(all(not x["managed"] for x in result["targets"]))
        preview = self.run_cli("preview", "kitty", "--auto")
        self.assertEqual(len(preview["operations"]), 2)
        self.assertEqual(preview["palette"]["accent"], DEFAULT["accent"])
        self.assertEqual(self.run_cli("auto")["updated"], [])
        self.assertEqual(sorted(self.root.rglob("*")), before)

    def test_backup_survives_rollback_and_never_clobbers(self):
        conf = self.put("kitty/kitty.conf", b"font_size 14")
        backup = Path(self.run_cli("preview", "kitty")["operations"][0]["path"])
        self.assertFalse(backup.exists())
        self.run_cli("apply", "kitty")
        self.run_cli("rollback", "kitty")
        self.assertEqual(backup.read_bytes(), conf.read_bytes())
        self.assertEqual(backup.stat().st_mode & 0o777, 0o600)
        backup.write_bytes(b"edited")
        self.assertIn("backup", self.run_cli("apply", "kitty", ok=False)["error"])
        self.assertEqual(conf.read_bytes(), b"font_size 14")

    def test_alacritty_export_and_xdg_detection(self):
        app = self.home / "data/applications/Alacritty.desktop"
        app.parent.mkdir(parents=True)
        app.touch()
        self.assertTrue(next(x["detected"] for x in self.run_cli("list")["targets"] if x["id"] == "alacritty"))
        self.run_cli("apply", "alacritty")
        self.assertIn(DEFAULT["bg"], (self.root / "alacritty/fenestra.toml").read_text())
        self.assertEqual(self.run_cli("auto")["updated"], [])
        self.run_cli("rollback", "alacritty")

    def test_kitty_exact_rollback_and_follow_changes(self):
        original = b"font_size 13\n# user's theme\nbackground #111111"
        conf = self.put("kitty/kitty.conf", original)
        preview = self.run_cli("preview", "kitty", "--auto")
        self.run_cli("apply", "kitty", "--auto", "--expect", preview["paletteDigest"])
        generated = self.root / "kitty/fenestra-colors.conf"
        self.assertTrue(conf.read_bytes().startswith(original + b"\n"))
        self.assertIn(b"background #1e1e2e", generated.read_bytes())
        before = generated.read_bytes()
        self.palette.write_text(json.dumps(dict(DEFAULT, bg="#f0e2d4", fg="#111111")))
        self.assertEqual(self.run_cli("auto")["updated"], ["kitty"])
        self.assertNotEqual(generated.read_bytes(), before)
        self.assertEqual(conf.read_bytes().count(b"include fenestra-colors.conf"), 1)
        self.run_cli("rollback", "kitty")
        self.assertEqual(conf.read_bytes(), original)
        self.assertFalse(generated.exists())

    def test_user_edits_outside_marker_survive(self):
        conf = self.put("kitty/kitty.conf", b"font_size 13")
        self.run_cli("apply", "kitty", "--auto")
        with conf.open("ab") as stream:
            stream.write(b"font_family Iosevka\n")
        self.run_cli("rollback", "kitty")
        self.assertEqual(conf.read_bytes(), b"font_size 13\nfont_family Iosevka\n")

    def test_conflict_blocks_overwrite_and_rollback(self):
        self.run_cli("apply", "kitty", "--auto")
        path = self.root / "kitty/fenestra-colors.conf"
        path.write_text("user owns this now")
        self.assertIn("kitty", self.run_cli("auto", ok=False)["errors"])
        self.assertIn("edited", self.run_cli("rollback", "kitty", ok=False)["error"])
        self.assertEqual(path.read_text(), "user owns this now")
        self.assertTrue(next(x for x in self.run_cli("list")["targets"] if x["id"] == "kitty")["conflict"])

    def test_unmanaged_and_symlink_are_untouched(self):
        path = self.put("kitty/fenestra-colors.conf", b"old user theme")
        self.assertIn("unmanaged", self.run_cli("apply", "kitty", ok=False)["error"])
        self.assertEqual(path.read_bytes(), b"old user theme")
        outside = self.home / "outside"
        outside.mkdir()
        (outside / "gtk.css").write_text("user data")
        (self.root / "gtk-3.0").symlink_to(outside, target_is_directory=True)
        self.assertIn("symlink", self.run_cli("apply", "gtk3", ok=False)["error"])
        self.assertEqual((outside / "gtk.css").read_text(), "user data")
        self.assertFalse((outside / "fenestra-colors.css").exists())

    def test_gtk_import_is_first_and_exact_rollback(self):
        for version in ("3", "4"):
            rel = f"gtk-{version}.0/gtk.css"
            original = b"/* previous theme */\nbutton { color: red; }\n"
            conf = self.put(rel, original)
            self.run_cli("apply", "gtk" + version)
            self.assertTrue(conf.read_bytes().startswith(b"/* BEGIN FENESTRA APP COLORS */\n@import"))
            self.assertTrue(conf.read_bytes().endswith(original))
            self.run_cli("rollback", "gtk" + version)
            self.assertEqual(conf.read_bytes(), original)
        conf = self.put("gtk-3.0/gtk.css", b'@charset "UTF-8";\nbutton {}')
        self.assertIn("encoding", self.run_cli("apply", "gtk3", ok=False)["error"])
        self.assertEqual(conf.read_bytes(), b'@charset "UTF-8";\nbutton {}')

    def test_preview_digest_rejects_changed_palette(self):
        digest = self.run_cli("preview", "kitty")["paletteDigest"]
        self.palette.write_text(json.dumps(dict(DEFAULT, accent="#aaccff")))
        self.assertIn("changed", self.run_cli("apply", "kitty", "--expect", digest, ok=False)["error"])
        self.assertFalse((self.root / "kitty").exists())

    def test_palette_validation_and_injection_rejected(self):
        self.palette.write_text(json.dumps(dict(DEFAULT, bg="#ffffff\ninclude malicious")))
        self.assertIn("invalid palette color", self.run_cli("apply", "kitty", ok=False)["error"])
        self.assertFalse((self.root / "kitty").exists())
        self.palette.write_text(json.dumps({"bg": "#111111", "fg": "#eeeeee", "accent": "#123456", "unknown": "<arbitrary>"}))
        self.run_cli("apply", "neovim")
        self.assertNotIn("arbitrary", (self.root / "nvim/colors/fenestra.lua").read_text())

    def test_browser_export_never_reads_or_edits_profiles(self):
        user = self.put("chromium/Default/Preferences", b"do not inspect")
        firefox = self.home / ".mozilla/firefox/profile/prefs.js"
        firefox.parent.mkdir(parents=True)
        firefox.write_bytes(b"do not inspect")
        for target in ("chromium", "firefox"):
            self.run_cli("apply", target)
            path = self.root / f"fenestra/theme-sync/{target}/manifest.json"
            manifest = json.loads(path.read_text())
            self.assertIn("theme", manifest)
            self.assertEqual(manifest["manifest_version"], 3 if target == "chromium" else 2)
            self.assertNotIn("permissions", manifest)
            self.run_cli("rollback", target)
            self.assertFalse(path.exists())
        self.assertEqual(user.read_bytes(), b"do not inspect")
        self.assertEqual(firefox.read_bytes(), b"do not inspect")

    def test_only_opted_in_targets_refresh(self):
        self.run_cli("apply", "kitty", "--auto")
        self.run_cli("apply", "firefox")
        path = self.root / "fenestra/theme-sync/firefox/manifest.json"
        old = path.read_bytes()
        self.palette.write_text(json.dumps(dict(DEFAULT, bg="#121212")))
        self.assertEqual(self.run_cli("auto")["updated"], ["kitty"])
        self.assertEqual(path.read_bytes(), old)

    @unittest.skipUnless(shutil.which("kitty"), "Kitty not installed")
    def test_kitty_real_config_parser(self):
        conf = self.put("kitty/kitty.conf", b"font_size 14\nbackground #ffffff\n")
        self.run_cli("apply", "kitty")
        code = ("from kitty.config import load_config; import sys; bad = []; "
                "options = load_config(sys.argv[1], accumulate_bad_lines=bad); "
                "assert not bad, bad; assert options.font_size == 14; "
                "assert int(options.background) == 0x1e1e2e, options.background")
        proc = subprocess.run(["kitty", "+runpy", code, str(conf)], env=self.env,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=10)
        self.assertEqual(proc.returncode, 0, proc.stdout)

    @unittest.skipUnless(shutil.which("nvim"), "Neovim not installed")
    def test_neovim_real_colorscheme_load(self):
        for background, shade in (("dark", "#101010"), ("light", "#eeeeee")):
            self.palette.write_text(json.dumps(dict(DEFAULT, bg=shade)))
            self.run_cli("apply", "neovim")
            proc = subprocess.run(["nvim", "--headless", "-u", "NONE", "+set runtimepath^=" + str(self.root / "nvim"),
                                   "+set background=" + ("dark" if background == "light" else "light"),
                                   "+colorscheme fenestra", "+lua assert(vim.g.colors_name == 'fenestra')",
                                   "+lua assert(vim.o.background == '" + background + "')", "+qa!"],
                                  env=self.env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=10)
            self.assertEqual(proc.returncode, 0, proc.stdout)
            self.assertNotIn("Error", proc.stdout)
            self.assertNotIn("E185", proc.stdout)


if __name__ == "__main__":
    unittest.main()
