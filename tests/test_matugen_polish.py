"""Accuracy and stale-write regressions for the existing wallpaper palette flow."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[1] / "shell" / "tools" / "matugen-palette.py"
spec = importlib.util.spec_from_file_location("palette_polish", SCRIPT)
mat = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mat)
DECODER = importlib.util.find_spec("PIL") or shutil.which("ffmpeg")


def luminance(color):
    channels = [v / 255 for v in bytes.fromhex(color[1:])]
    return sum(k * (v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4)
               for k, v in zip((.2126, .7152, .0722), channels))


def contrast(a, b):
    lo, hi = sorted((luminance(a), luminance(b)))
    return (hi + .05) / (lo + .05)


class PalettePolishTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.image = self.root / "wallpaper.ppm"
        self.cfg = self.root / "waypaper.ini"
        self.cfg.write_text(f"[Settings]\nwallpaper = {self.image}\n")
        self.out = self.root / "out"
        self.target = self.out / "matugen-colors.json"
        self.out.mkdir()
        self.argv = [str(SCRIPT), "--wallpaper", "--waypaper-only", "--waypaper-config",
                     str(self.cfg), "--config-dir", str(self.out)]

    def scene(self, *bands):
        row = b"".join(bytes.fromhex(c) * n for c, n in bands)
        return b"P6\n%d 100\n255\n" % (len(row) // 3) + row * 100

    def apply(self, *flags, no_site=False):
        command = [sys.executable] + (["-S"] if no_site else []) + self.argv + list(flags)
        p = subprocess.run(command, capture_output=True, text=True, timeout=40)
        self.assertEqual(p.returncode, 0, p.stderr)
        return json.loads(self.target.read_text())

    @unittest.skipUnless(shutil.which("matugen") and DECODER, "requires Matugen and Pillow or FFmpeg")
    def test_wallpaper_seeds_and_paired_inks(self):
        for bands in [
            [("ece2d9", 100)],                   # warm snow, previously fixed gray
            [("ece2d9", 99), ("00d918", 1)],    # a vivid outlier, previously green
            [("c8c8c8", 98), ("ff0098", 2)],    # neutral with a tiny vivid object
            [("c4c9d8", 100)],                  # cool pastel
            [("4b4b4b", 65), ("dbdbdb", 35)],  # a grayscale photograph
            [("242038", 100)],                  # near-black with a cast
            [("1454bf", 100)],                  # ordinary blue, unchanged
        ]:
            self.image.write_bytes(self.scene(*bands))
            for mode in ("light", "dark"):
                with self.subTest(bands=bands, mode=mode):
                    palette = self.apply("--mode", mode)
                    self.assertEqual(palette["sourceColor"], "#" + bands[0][0])
                    for fg, bg in [("fg", "bg"), ("fgMuted", "surface"), ("teal", "surface"),
                                   ("materialOnPrimary", "accent"),
                                   ("materialOnPrimaryContainer", "materialPrimaryContainer")]:
                        self.assertGreaterEqual(contrast(palette[fg], palette[bg]), 4.5, (fg, bg))

    @unittest.skipUnless(shutil.which("matugen") and shutil.which("ffmpeg"), "requires Matugen and FFmpeg")
    def test_muted_wallpaper_without_pillow(self):
        self.image.write_bytes(self.scene(("ece2d9", 98), ("00d918", 2)))
        self.assertEqual(self.apply(no_site=True)["sourceColor"], "#ece2d9")

    @unittest.skipUnless(shutil.which("matugen"), "requires Matugen")
    def test_multicolor_wallpaper_keeps_matugen_ranking(self):
        self.image.write_bytes(self.scene(("1d2a42", 62), ("e9a032", 25), ("a69ac3", 13)))
        config = self.root / "empty.toml"
        config.write_text("[config]\n[templates]\n")
        colors = subprocess.check_output(["matugen", "image", str(self.image), "--config", str(config),
                                          "--dry-run", "--type", "scheme-fidelity", "--resize-filter",
                                          "lanczos3", "--show-source-colors"], text=True).split()
        self.assertEqual(self.apply()["sourceColor"], colors[0].lower())

    def test_palette_not_published_if_same_size_and_mtime_wallpaper_replaced(self):
        self.image.write_bytes(self.scene(("ece2d9", 100)))
        self.target.write_text("original")
        old = self.image.stat()
        def generate(*_args):
            replacement = self.image.with_suffix(".tmp")
            replacement.write_bytes(self.scene(("1454bf", 100)))
            os.utime(replacement, ns=(old.st_atime_ns, old.st_mtime_ns))
            replacement.replace(self.image)
            return {"accent": "#abcdef"}, self.image
        with patch.object(sys, "argv", self.argv), patch.object(mat, "generate", generate):
            self.assertEqual(mat.main(), 7)
        self.assertEqual(self.target.read_text(), "original")
        self.assertFalse((self.out / ".last-wallpaper-source.json").exists())

    def test_marker_describes_generated_bytes_even_if_another_writer_wins(self):
        self.image.write_bytes(self.scene(("ece2d9", 100)))
        save = mat.atomic_write
        def interleaved(path, text):
            save(path, text)
            if path == self.target:
                save(path, '{"accent":"#ff0000"}')
        with patch.object(sys, "argv", self.argv), patch.object(mat, "atomic_write", interleaved), \
                patch.object(mat, "generate", return_value=({"accent": "#abcdef"}, self.image)):
            self.assertEqual(mat.main(), 0)
        with patch.object(sys, "argv", self.argv + ["--probe"]):
            self.assertEqual(mat.main(), 10)
