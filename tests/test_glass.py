"""Glass asset checks and an opt-in Quickshell render test."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
import zlib

from qml_fixture import stage_fixture


GLASS = Path(__file__).resolve().parents[1] / "shell" / "liquid-glass"


class GlassTests(unittest.TestCase):
    def test_shader_bindings(self):
        # Check the shipped Qt 6 packs even on CI machines without Qt or qsb.
        stages = {"liquidglass": "LiquidGlass", "blur": "GlassSource", "silk": "LensDemo"}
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
                # The native-only branch has its own binding check below.
                block = re.sub(r"#else.*?#endif", "", block, flags=re.S)
                names = re.findall(r"\b\w+\s+(\w+)\s*;", block)
                names += re.findall(r"uniform sampler2D\s+(\w+)\s*;", glsl)
                for name in names:
                    # Qt serializes the reflection names as big-endian QStrings.
                    self.assertTrue(name.encode("utf-16-be") in payload, name)
                    if not name.startswith("qt_"):
                        self.assertRegex(qml, rf"property\s+\w+\s+{name}\s*:")

    def test_native_panels_do_not_sample_a_background(self):
        surface = (GLASS.parent / "GlassSurface.qml").read_text()
        self.assertIn("liquid-glass/shaders/native.frag.qsb", surface)
        native = zlib.decompress((GLASS / "shaders/native.frag.qsb").read_bytes()[4:])
        for name in ("body", "shine", "profile", "finish", "tint", "rim", "glow", "material", "joins"):
            self.assertTrue(name.encode("utf-16-be") in native, name)
            self.assertRegex(surface, rf"property\s+\w+\s+{name}\s*:")
        for name in ("backdrop", "blurred"):
            self.assertFalse(name.encode("utf-16-be") in native, name)
        self.assertNotIn("SilkDesktop", (GLASS.parent / "shell.qml").read_text())

    @unittest.skipUnless(os.getenv("FENESTRA_TEST_QSB") == "1", "requires matching qsb and spirv-dis")
    def test_native_shader_rebuild(self):
        qsb = os.environ.get("QSB", "/usr/lib/qt6/bin/qsb")

        def inspect(pack):
            # qsb -d includes the reflection and text backends, but only
            # prints the byte count for SPIR-V. Compare that stage separately.
            dump = subprocess.check_output([qsb, "-d", str(pack)])
            binary = Path(tmp) / "native.spv"
            subprocess.run([qsb, "-x", "spirv,100", "-o", str(binary), str(pack)], check=True)
            assembly = subprocess.check_output(["spirv-dis", "--raw-id", str(binary)], text=True)
            decorations, instructions = [], []
            for line in assembly.splitlines():
                if line.strip().startswith(("OpDecorate ", "OpMemberDecorate ")):
                    decorations.append(line)
                else:
                    instructions.append(line)
            return dump, sorted(decorations), instructions

        with tempfile.TemporaryDirectory() as tmp:
            rebuilt = Path(tmp) / "native.frag.qsb"
            subprocess.run([qsb, "--qt6", "-D", "NATIVE_GLASS", "-o", str(rebuilt),
                            str(GLASS / "shaders/liquidglass.frag")], check=True)
            self.assertEqual(inspect(rebuilt), inspect(GLASS / "shaders/native.frag.qsb"))

    @unittest.skipUnless(os.getenv("FENESTRA_TEST_GLASS") == "1", "requires Quickshell and Wayland")
    def test_launcher_and_control_center(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / ".config"
            shell = shutil.copytree(GLASS.parent, config / "quickshell")
            # Never run session or power commands, even if the keyboard guard regresses.
            power = shell / "controlcenter/CCPowerPage.qml"
            source, count = re.subn(r"cmd: (?:\[[^\]]+\]|CompositorService\.logoutCommand)", 'cmd: ["/bin/false"]', power.read_text())
            self.assertEqual(count, 5)
            power.write_text(source)
            script = stage_fixture(shell, "glass.qml")
            # Exercise an existing config with the obsolete wallpaper option.
            style = json.loads((shell / "ui-style.default.json").read_text())
            style.update(uiStyle="glass", glassSilk=True)
            (shell / "ui-style.json").write_text(json.dumps(style))
            image = home / "panel.ppm"
            # Exercise the pages, not an external network, package service or live power bus.
            stubs = home / "bin"
            stubs.mkdir()
            for name in ("curl", "checkupdates", "pacman", "nmcli", "bluetoothctl", "powerprofilesctl"):
                (stubs / name).symlink_to("/bin/false")
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config), PANEL_IMAGE=str(image),
                       XDG_CACHE_HOME=str(home / ".cache"), XDG_STATE_HOME=str(home / ".state"),
                       XDG_DATA_HOME=str(home / ".local/share"), PATH=str(stubs) + os.pathsep + os.environ["PATH"],
                       FENESTRA_NO_SHELL_UPDATE_CHECK="1", DBUS_SYSTEM_BUS_ADDRESS="unix:path="+tmp+"/absent")
            result = subprocess.run(["qs", "-p", str(script)], cwd=home, env=env,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    text=True, timeout=20)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn("GLASS_OVERLAYS_OK", result.stdout)
            self.assertNotRegex(result.stdout, r"(TypeError|ReferenceError|Binding loop detected)")
            font = json.loads((shell / "font-config.json").read_text())
            self.assertEqual(font["scale"], 0.9)
            self.assertIn("PANEL_IMAGE_OK", result.stdout)
            saved = json.loads((shell / "ui-style.json").read_text())
            self.assertEqual(saved["uiStyle"], "material")
            self.assertIs(saved["sheenEnabled"], False)
            self.assertEqual(saved["glassOpacity"], 0.83)
            pixel = self.read_red_channel(image, 384, 224)
            # Opposite corners catch the light. The shadow fades outside
            # the original bounds without filling the whole transparent area.
            self.assertGreater(pixel(74, 24), pixel(309, 24) + 20)
            self.assertGreater(pixel(309, 199), pixel(74, 199) + 20)
            self.assertLess(pixel(192, 204), pixel(192, 222) - 5)
            self.assertAlmostEqual(pixel(192, 222), 128, delta=2)
            # Preserve detail through the face but attenuate white behind text.
            self.assertGreater(pixel(288, 112) - pixel(96, 112), 80)
            self.assertLess(pixel(288, 112), 200)

    def read_red_channel(self, image, width, height):
        fmt, size, maximum, pixels = image.read_bytes().split(b"\n", 3)
        self.assertEqual((fmt, maximum), (b"P6", b"255"))
        w, h = map(int, size.split())

        def pixel(x, y):
            # Sample the same logical coordinates on HiDPI outputs.
            px, py = int((x + 0.5) * w / width), int((y + 0.5) * h / height)
            return pixels[(py * w + px) * 3]

        return pixel

    @unittest.skipUnless(os.getenv("FENESTRA_TEST_GLASS") == "1", "requires Quickshell and Wayland")
    def test_refraction_does_not_fold(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = shutil.copytree(GLASS, Path(tmp) / "glass")
            script = stage_fixture(root, "glass-edge.qml", "../shell/liquid-glass")
            image = root / "edge.ppm"
            result = subprocess.run(["qs", "-p", str(script)], cwd=root,
                                    env=dict(os.environ, EDGE_IMAGE=str(image)),
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    text=True, timeout=20)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn("EDGE_IMAGE_OK", result.stdout)
            pixel = self.read_red_channel(image, 480, 256)

            def column(x):
                return [pixel(x, y) for y in range(256)]

            reference = column(5)
            for x, depth in ((120, 17), (360, 4)):
                with self.subTest(x=x):
                    profile = column(x)
                    # A grayscale ramp must remain ordered across both edges.
                    for y, (a, b) in enumerate(zip(profile, profile[1:])):
                        self.assertGreaterEqual(b, a - 1, f"fold at y={y}")
                        self.assertLessEqual(b, a + 10, f"jump at y={y}")
                    self.assertAlmostEqual(profile[128], reference[128], delta=1)
                    self.assertGreater(profile[28 + depth], reference[28 + depth] + 2)
                    self.assertLess(profile[227 - depth], reference[227 - depth] - 2)
