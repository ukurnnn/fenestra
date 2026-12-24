"""Exercise the isolated gallery navigation and render a synthetic collection."""
import math
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from qml_fixture import stage_fixture

SHELL = Path(__file__).resolve().parents[1] / "shell"


def synthetic_frame(index):
    """An abstract landscape, intentionally synthetic and private-data-free."""
    palettes = [((18, 49, 80), (88, 160, 194)), ((90, 48, 77), (249, 159, 144)),
                ((34, 51, 91),(119, 122, 216)), ((22, 63, 53),(161, 197, 149)),
                ((63, 78, 123),(242, 195, 146)), ((55, 24, 48),(201, 88, 99)),
                ((24, 74, 94),(125, 196, 198)), ((52, 62, 103),(182, 191, 215))]
    a, b = palettes[index]
    w, h = 320, 180
    data = bytearray()
    for y in range(h):
        t = y / h
        for x in range(w):
            wave = 0.62 + 0.12 * math.sin(x * 0.021 + index) + .05 * math.cos(x * .07)
            back = [round(u + (v-u)*t) for u, v in zip(a,b)]
            # Geometric moon and layered mountain silhouettes.
            if (x-(220+index*3))**2 + (y-47)**2 < 21**2:
                back = [min(255, u+65) for u in back]
            if t > wave:
                back = [round(u * .58) for u in back]
            if t > .79 + .05*math.sin(x*.04):
                back = [round(u * .70) for u in back]
            data.extend(back)
    return f"P6\n{w} {h}\n255\n".encode() + data


@unittest.skipUnless(shutil.which("qs"), "requires Quickshell")
class WallpaperGalleryTests(unittest.TestCase):
    def test_virtual_gallery_matrix(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            shell = shutil.copytree(SHELL, home / "config/quickshell")
            for i in range(8):
                (home / f"synthetic-{i}.ppm").write_bytes(synthetic_frame(i))
            (shell / "ui-style.json").write_bytes((shell / "ui-style.default.json").read_bytes())
            script = stage_fixture(shell, "gallery-wallpaper.qml")
            env = dict(HOME=tmp, LANG="C.UTF-8", PATH=os.environ["PATH"], XDG_CONFIG_HOME=str(home / "config"),
                       XDG_RUNTIME_DIR=tmp, XDG_STATE_HOME=str(home / "state"), XDG_CACHE_HOME=str(home / "cache"),
                       XDG_DATA_HOME=str(home / "data"), QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                       DBUS_SESSION_BUS_ADDRESS="unix:path="+tmp+"/absent", FENESTRA_NO_AUTOMATION="1",
                       FENESTRA_NO_SHELL_UPDATE_CHECK="1", QS_DISABLE_CRASH_HANDLER="1")
            result = subprocess.run(["qs", "-p", str(script)], cwd=home, env=env,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=30)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertNotRegex(result.stdout, r"GALLERY_FAIL|TypeError|ReferenceError|Binding loop|Cannot assign|Unable to assign")
            self.assertIn("GALLERY_NAV_OK", result.stdout)
            self.assertIn("GALLERY_OK", result.stdout)
            self.assertEqual(result.stdout.count("GALLERY_FRAME"), 5, result.stdout)
            # Verify actual frames (not just layout metadata), and allow the
            # reviewer to receive a copy of the isolated synthetic render.
            destination = os.getenv("FENESTRA_GALLERY_SCREENSHOTS")
            for name in ("material-1.png", "glass-1.png", "classic-1.5.png", "material-1.5.png", "material-1.5-compact.png"):
                frame = home / name
                self.assertGreater(frame.stat().st_size, 4000, result.stdout)
                if destination:
                    shutil.copy2(frame, destination)
