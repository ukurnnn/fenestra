"""Glass asset checks and an opt-in Quickshell render test."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
import zlib


GLASS = Path(__file__).resolve().parents[1] / "shell" / "liquid-glass"


class GlassTests(unittest.TestCase):
    def test_shader_bindings(self):
        # Check the shipped Qt 6 packs even on CI machines without Qt or qsb.
        stages = {"liquidglass": "LiquidGlass", "blur": "GlassSource", "silk": "Silk"}
        for shader, component in stages.items():
            with self.subTest(shader=shader):
                qml = (GLASS / "components" / (component + ".qml")).read_text()
                source = GLASS / "shaders" / (shader + ".frag")
                pack = source.with_suffix(".frag.qsb")
                self.assertIn("../shaders/" + pack.name, qml)
                data = pack.read_bytes()
                # Qt qCompress prefixes its zlib stream with the uncompressed size.
                payload = zlib.decompress(data[4:])
                self.assertEqual(len(payload), int.from_bytes(data[:4], "big"))
                glsl = source.read_text()
                block = glsl.split("uniform buf {", 1)[1].split("};", 1)[0]
                names = re.findall(r"\b\w+\s+(\w+)\s*;", block)
                names += re.findall(r"uniform sampler2D\s+(\w+)\s*;", glsl)
                for name in names:
                    # Qt serializes the reflection names as big-endian QStrings.
                    self.assertTrue(name.encode("utf-16-be") in payload, name)
                    if not name.startswith("qt_"):
                        self.assertRegex(qml, rf"property\s+\w+\s+{name}\s*:")

    @unittest.skipUnless(os.getenv("FENESTRA_TEST_GLASS") == "1", "requires qs and a shader-capable display")
    def test_popup_matches_preview(self):
        with tempfile.TemporaryDirectory() as tmp:
            # Quickshell only resolves imports inside the active config tree.
            folder = Path(tmp)
            for name in ("components", "shaders"):
                shutil.copytree(GLASS / name, folder / name)
            shutil.copyfile(Path(__file__).with_name("glass.qml"), folder / "glass.qml")
            result = subprocess.run(["qs", "-p", str(folder / "glass.qml")], cwd=folder,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    text=True, timeout=20)
            self.assertEqual(result.returncode, 0, result.stdout)

            def read_frame(name):
                path = folder / (name + ".ppm")
                self.assertTrue(path.is_file(), result.stdout)
                fmt, size, depth, pixels = path.read_bytes().split(b"\n", 3)
                width, height = map(int, size.split())
                self.assertEqual((fmt, depth, len(pixels)), (b"P6", b"255", width * height * 3))
                self.assertAlmostEqual(width / 564, height / 338, delta=0.005)

                def sample(x, y):
                    # grabToImage returns physical pixels, including fractional scaling.
                    col, row = int((x + 0.5) * width / 564), int((y + 0.5) * height / 338)
                    start = (row * width + col) * 3
                    return pixels[start:start + 3]

                return sample

            player = read_frame("player")
            preview = read_frame("preview")
            # Sample white glyphs, the tinted face and the heart bubble. Two
            # identical empty or transparent renders must not count as a match.
            for x, y, rgb in [(170, 170, (255, 255, 255)), (229, 170, (255, 255, 255)),
                              (330, 169, (197, 161, 121)), (400, 150, (54, 120, 233)),
                              (212, 150, (112, 109, 220))]:
                actual = player(x, y)
                self.assertLess(max(abs(a - b) for a, b in zip(actual, rgb)), 16, (x, y, tuple(actual)))
            # Exclude the surrounding wallpaper. Its per-pixel grain depends
            # on whether Qt drew it to the window or an offscreen texture.
            delta = [abs(a - b) for y in range(129, 209) for x in range(114, 450)
                     for a, b in zip(player(x, y), preview(x, y))]
            self.assertLess(sum(delta) / len(delta), 1.5)
