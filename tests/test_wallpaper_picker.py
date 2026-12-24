"""Wallpaper picker helper: no live daemon, palette write or user config access."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "shell/tools/wallpaper-picker.py"
SPEC = importlib.util.spec_from_file_location("wallpaper_picker", SCRIPT)
PICKER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PICKER)


class WallpaperPickerTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.temp = Path(tmp.name)
        self.home = self.temp / "home"
        self.collection = self.home / "Pictures/Wallpapers"
        self.collection.mkdir(parents=True)
        self.config = self.home / ".config"
        self.bin = self.temp / "bin"
        self.bin.mkdir()
        self.calls = self.temp / "calls.jsonl"
        self.daemon = self.temp / "daemon.json"
        self.state = self.config / "fenestra/wallpaper-picker.json"
        self.env = {"HOME": str(self.home), "XDG_CONFIG_HOME": str(self.config),
                    "PATH": str(self.bin), "WALLPAPER_FAKE_DAEMON": str(self.daemon),
                    "WALLPAPER_CALLS": str(self.calls), "LANG": "C.UTF-8"}
        self.image = self.collection / "blue space #пример.png"
        self.image.write_bytes(b"not decoded by gallery")
        self.second = self.collection / "Other.JPG"
        self.second.write_bytes(b"test")
        self.daemon.write_text(json.dumps({"DP-1": str(self.image), "DP-2": str(self.image)}))

    def stub(self, name, source):
        target = self.bin / name
        target.write_text(f"#!{sys.executable}\n" + source)
        target.chmod(0o700)

    def fake_backend(self, name="awww", *, plain=False, fail_apply=False, offline=False):
        self.stub(name, f"""import json, os, pathlib, sys
args = sys.argv[1:]
path = pathlib.Path(os.environ['WALLPAPER_FAKE_DAEMON'])
with open(os.environ['WALLPAPER_CALLS'], 'a') as log:
    print(json.dumps([{name!r}, *args]), file=log)
state = json.loads(path.read_text())
if args[0] == 'query':
    if {offline!r}: sys.exit(1)
    if '--json' in args:
        if {plain!r}: sys.exit(1)
        print(json.dumps([{{'name': name, 'displaying': {{'image': value}}}} for name, value in state.items()]))
    else:
        for name, value in state.items():
            print(f': {{name}}: 1920x1080, scale: 1, currently displaying: image: {{value}}')
    sys.exit(0)
if args[0] != 'img': sys.exit(90)
if {fail_apply!r}:
    print('mock failure', file=sys.stderr)
    sys.exit(1)
output = args[args.index('--outputs') + 1] if '--outputs' in args else None
for name in state:
    if not output or output == name:
        state[name] = args[-1]
path.write_text(json.dumps(state))
""")

    def run_picker(self, *args, ok=True):
        result = subprocess.run([sys.executable, "-I", "-B", "-S", str(SCRIPT), *map(str, args)],
                                env=self.env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                text=True, timeout=40)
        if ok:
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        else:
            self.assertNotEqual(result.returncode, 0, result.stderr + result.stdout)
        return json.loads(result.stdout)

    def get_calls(self):
        return [json.loads(line) for line in self.calls.read_text().splitlines()] if self.calls.exists() else []

    def test_list_is_readonly_and_encodes_uri(self):
        self.fake_backend()
        (self.collection / "notes.md").write_text("no")
        (self.collection / ".private.png").write_bytes(b"hidden")
        nested = self.collection / "sub"
        nested.mkdir()
        (nested / "test.webp").write_bytes(b"test")
        (self.collection / "outside.png").symlink_to(self.temp / "elsewhere.png")
        (self.temp / "elsewhere.png").write_bytes(b"not inside")
        (self.collection / "linked").symlink_to(nested, target_is_directory=True)
        os.mkfifo(self.collection / "fifo.jpg")
        result = self.run_picker("list", "--output", "DP-1")
        self.assertEqual(result["directory"], str(self.collection))
        self.assertEqual(result["backend"], "awww")
        self.assertEqual(result["current"], str(self.image))
        self.assertEqual([x["name"] for x in result["items"]], [self.image.name, self.second.name, "test.webp"])
        row = result["items"][0]
        self.assertTrue(row["current"])
        self.assertFalse(row["favorite"])
        self.assertEqual(row["uri"], self.image.as_uri())
        self.assertFalse(self.config.exists())
        self.assertEqual(self.get_calls(), [["awww", "query", "--json"]])

    def test_explicit_folder_and_favorite_persistence(self):
        folder = self.home / "A separate collection"
        folder.mkdir()
        item = folder / "New.png"
        item.write_bytes(b"test")
        self.assertEqual(self.run_picker("list", "--directory", folder)["directory"], str(folder))
        self.assertFalse(self.state.exists())
        self.run_picker("directory", "--directory", folder)
        first = self.run_picker("favorite", "--path", item)
        self.assertTrue(first["items"][0]["favorite"])
        self.assertTrue(self.run_picker("list")["items"][0]["favorite"])
        second = self.run_picker("favorite", "--path", item)
        self.assertFalse(second["items"][0]["favorite"])
        self.assertEqual(json.loads(self.state.read_text())["favorites"], [])
        self.assertEqual(stat.S_IMODE(self.state.stat().st_mode), 0o600)
        self.assertEqual(self.get_calls(), [])

    def test_default_xdg_pictures_and_waypaper_fallback(self):
        self.config.mkdir()
        other = self.home / "Изображения/Wallpapers"
        other.mkdir(parents=True)
        (self.config / "user-dirs.dirs").write_text('XDG_PICTURES_DIR="$HOME/Изображения"\n')
        self.assertEqual(self.run_picker("list")["directory"], str(other))
        other.rmdir()
        self.assertEqual(self.run_picker("list")["directory"], str(self.collection))
        shutil.rmtree(self.collection)
        folder = self.home / "Custom wallpapers"
        folder.mkdir()
        waypaper = self.config / "waypaper/config.ini"
        waypaper.parent.mkdir()
        waypaper.write_text(f"[Settings]\nfolder = ~/Custom wallpapers\nwallpaper = somebody.png\n")
        before = waypaper.read_bytes()
        self.assertEqual(self.run_picker("list")["directory"], str(folder))
        self.assertEqual(waypaper.read_bytes(), before)
        self.assertFalse(self.state.exists())

    def test_missing_folder_and_daemon(self):
        shutil.rmtree(self.collection)
        result = self.run_picker("list")
        self.assertTrue(result["directoryMissing"])
        self.assertEqual(result["items"], [])
        self.assertEqual(result["backend"], "")
        self.assertFalse(self.config.exists())

    def test_apply_targets_only_requested_output_and_uses_audited_argv(self):
        self.fake_backend()
        response = self.run_picker("apply", "--path", self.second, "--output", "DP-2", "--transition", "grow")
        self.assertEqual(response, {"ok": True, "path": str(self.second), "current": str(self.second), "backend": "awww"})
        state = json.loads(self.daemon.read_text())
        self.assertEqual(state, {"DP-1": str(self.image), "DP-2": str(self.second)})
        self.assertEqual(self.get_calls(), [["awww", "query", "--json"],
            ["awww", "img", "--transition-type", "grow", "--transition-duration", "0.9", "--transition-fps", "60", "--outputs", "DP-2", "--", str(self.second)],
            ["awww", "query", "--json"]])
        self.assertFalse(self.config.exists())
        self.assertEqual(self.run_picker("list")["current"], "")

    def test_falls_back_to_swww_if_no_awww_daemon(self):
        self.fake_backend("awww", offline=True)
        self.fake_backend("swww", plain=True)
        result = self.run_picker("apply", "--path", self.image, "--transition", "none")
        self.assertEqual(result["backend"], "swww")
        self.assertIn(["swww", "img", "--transition-type", "none", "--", str(self.image)], self.get_calls())
        self.assertTrue(all(call[1] == "query" for call in self.get_calls() if call[0] == "awww"))

    def test_invalid_images_and_failed_apply_never_write_config(self):
        self.fake_backend(fail_apply=True)
        external = self.temp / "outside.png"
        external.write_bytes(b"test")
        escape = self.collection / "escape.png"
        escape.symlink_to(external)
        notimage = self.collection / "file.sh"
        notimage.write_text("echo no")
        for bad in (external, escape, notimage, self.collection, self.collection / "gone.png"):
            response = self.run_picker("apply", "--path", bad, ok=False)
            self.assertFalse(response["ok"])
        self.assertFalse(self.calls.exists())
        response = self.run_picker("apply", "--path", self.image, "--output", "DP-99", ok=False)
        self.assertFalse(response["ok"])
        self.assertTrue(all(call[1] == "query" for call in self.get_calls()))
        response = self.run_picker("apply", "--path", self.image, ok=False)
        self.assertIn("mock failure", response["error"])
        self.assertFalse(self.config.exists())

    def test_preview_uses_existing_helper_without_writes_or_daemon(self):
        self.stub("matugen", """import json, sys, pathlib
args = sys.argv[1:]
assert '--dry-run' in args and '--json' in args
config = pathlib.Path(args[args.index('--config') + 1])
assert config.read_text() == '[config]\\n[templates]\\n'
mode = args[args.index('--mode') + 1]
roles = ['surface','surface_container','surface_container_high','outline','on_surface','on_surface_variant','primary','secondary','error','source_color','outline_variant','primary_container','on_primary_container','on_primary','tertiary']
print(json.dumps({'colors': {role: {mode:{'color':'#6a7bac'}} for role in roles}}))
""")
        self.config.mkdir()
        shell = self.config / "quickshell"
        shell.mkdir()
        permanent = shell / "matugen-colors.json"
        permanent.write_text('{"accent":"#123456"}')
        marker = shell / ".last-wallpaper-path"
        marker.write_text("unchanged")
        response = self.run_picker("preview", "--path", self.image, "--mode", "light")
        self.assertEqual(response["palette"]["accent"], "#6a7bac")
        self.assertEqual(response["path"], str(self.image))
        self.assertEqual(response["mode"], "light")
        self.assertEqual(permanent.read_text(), '{"accent":"#123456"}')
        self.assertEqual(marker.read_text(), "unchanged")
        self.assertFalse(self.state.exists())
        self.assertFalse(self.calls.exists())

    def test_no_daemon_and_no_matugen_are_clear_errors(self):
        response = self.run_picker("apply", "--path", self.image, ok=False)
        self.assertIn("No responsive", response["error"])
        response = self.run_picker("preview", "--path", self.image, ok=False)
        self.assertIn("matugen", response["error"])
        self.assertFalse(self.config.exists())

    def test_invalid_output_and_transition_are_json_errors_without_side_effects(self):
        self.fake_backend()
        for extra in (("--output", "DP-1,DP-2"), ("--transition", "shell;cmd")):
            response = self.run_picker("apply", "--path", self.image, *extra, ok=False)
            self.assertFalse(response["ok"])
        self.assertFalse(self.calls.exists())
        self.assertFalse(self.config.exists())

    def test_invalid_state_never_overwritten(self):
        self.state.parent.mkdir(parents=True)
        self.state.write_text("corrupt!")
        for action in ("favorite", "directory"):
            args = ("--path", self.image) if action == "favorite" else ("--directory", self.collection)
            self.run_picker(action, *args, ok=False)
            self.assertEqual(self.state.read_text(), "corrupt!")

    def test_large_collection_capped_and_symlinks_not_followed(self):
        for i in range(1200):
            (self.collection / f"image-{i:04}.jpg").touch()
        result = self.run_picker("list")
        self.assertEqual(len(result["items"]), 1202)
        self.assertFalse(result["truncated"])
        with patch.object(PICKER, "MAX_ITEMS", 42):
            images, truncated = PICKER.scan_images(self.collection)
        self.assertEqual(len(images), 42)
        self.assertTrue(truncated)


if __name__ == "__main__":
    unittest.main()
