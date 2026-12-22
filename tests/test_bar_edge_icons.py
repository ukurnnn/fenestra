"""Render the production Bar page. Verify the painted rails, not a font mapping."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

from qml_fixture import stage_fixture


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("qs"), "requires Quickshell")
class BarEdgeIconTests(unittest.TestCase):
    def test_painted_screen_edges(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            shell = shutil.copytree(ROOT / "shell", home / "config/quickshell")
            script = stage_fixture(shell, "bar-edge-icons.qml")
            env = dict(os.environ, HOME=tmp, XDG_RUNTIME_DIR=tmp, XDG_CONFIG_HOME=str(home / "config"),
                       XDG_CACHE_HOME=str(home / "cache"), XDG_STATE_HOME=str(home / "state"),
                       XDG_DATA_HOME=str(home / "data"), QT_QPA_PLATFORM="offscreen",
                       QT_QUICK_BACKEND="software", QT_SCALE_FACTOR="1", FENESTRA_NIRI_GLASS="0",
                       DBUS_SESSION_BUS_ADDRESS="unix:path=" + tmp + "/no-bus",
                       DBUS_SYSTEM_BUS_ADDRESS="unix:path=" + tmp + "/no-system-bus")
            for key in ("NIRI_SOCKET", "WAYLAND_DISPLAY", "DISPLAY"):
                env.pop(key, None)
            res = subprocess.run(["qs", "-p", str(script)], env=env, cwd=home, stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT, text=True, timeout=20)
            self.assertEqual(res.returncode, 0, res.stdout)
            self.assertNotRegex(res.stdout, r"EDGE_ICON_FAIL|TypeError|ReferenceError|Cannot assign")
            frames = re.findall(r"EDGE_FRAME (\w+-\w+-\d+) (\[.*\])", res.stdout)
            self.assertEqual({name for name, _ in frames},
                             {f"{s}-{p}-{z}" for s in ("glass", "classic", "material")
                              for p in ("dark", "light") for z in (100, 150)}, res.stdout)
            for name, shapes in frames:
                fmt, size, maximum, data = (home / (name + ".ppm")).read_bytes().split(b"\n", 3)
                w, h = map(int, size.split())
                self.assertEqual((fmt, maximum, len(data)), (b"P6", b"255", w*h*3))
                edges = json.loads(shapes)
                self.assertCountEqual([e[0] for e in edges], ["top", "bottom", "left", "right"])
                for edge, x, y, iw, ih in edges:
                    with self.subTest(frame=name, edge=edge):
                        def pixel(px, py):
                            offset = ((y+py)*w+x+px)*3
                            return data[offset:offset+3]
                        # Read the centerline near each inner edge. The filled rail
                        # must differ from the empty center only on the chosen side.
                        k = 6 if name.endswith("-150") else 4
                        points = {"top": (iw//2, k), "bottom": (iw//2, ih-1-k),
                                  "left": (k, ih//2), "right": (iw-1-k, ih//2)}
                        bg = pixel(iw//2, ih//2)
                        for side, point in points.items():
                            color = pixel(*point)
                            if side == edge:
                                self.assertGreater(max(abs(a-b) for a,b in zip(color,bg)), 35, side)
                            else:
                                self.assertEqual(color, bg, side)
