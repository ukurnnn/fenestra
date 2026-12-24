"""Opt-in, full-output integration matrix. See docs/POLISH-VALIDATION.md."""
import io
import itertools
import json
import os
from pathlib import Path
import shutil
import subprocess
import unittest

import test_bar_edges_ipc as display

# Only the disposable copy receives these hooks. Open real pages over public IPC
# and press their existing mode, palette and bar-edge controls, not mock setters.
HOOK = """
    IpcHandler {
        target: "polishqa"
        function inputScale(zoom: real): void { FontConfig.setScale(zoom) }
        function palette(mode: string): bool {
            if (controlCenter.currentPage !== "colors" || controlCenter.themeApplyBusy) return false
            const groups = controlCenter.activePage?.gridNavigation?.groups
            if (!groups) return false
            if (controlCenter.activeColorPreset !== "catppuccin" || !Theme.primaryColorsLoaded) {
                for (let i=0; i<groups[4].count; i++) {
                    const tile = groups[4].itemAt(i)
                    if (tile?.modelData.id === "catppuccin") { tile.clicked(); return true }
                }
                return false
            }
            if (controlCenter.colorMode !== mode) groups[2][0].click()
            return true
        }
        function read(): string {
            const v = BarConfig.vertical, n = v ? sideRailLoader.item?.notchItem
                : mainPanel.horizontalOverflow ? overflowBackground : dynamicBar
            if (!n || !n.visible || !controlCenter.activePage) return "{}"
            const r = mainPanel.itemRect(n)
            return JSON.stringify({style:Theme.renderStyle, mode:controlCenter.colorMode,
                palette:controlCenter.activeColorPreset, loaded:Theme.primaryColorsLoaded,
                busy:controlCenter.themeApplyBusy, paletteBg:Theme.matugenColors.bg,
                edge:n.attachedEdge, zoom:FontConfig.scale, route:controlCenter.currentPage,
                screen:mainPanel.screen.name, dimensions:[mainPanel.screen.width, mainPanel.screen.height],
                panel:[mainPanel.width,mainPanel.height], notch:[r.x,r.y,r.width,r.height]})
        }
    }
    PanelWindow {
        anchors { top:true; bottom:true; left:true; right:true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "fenestra-qa-backdrop"
        mask: Region {}
        color:"#27384f"
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_POLISH_MATRIX") == "1"
                     and os.getenv("FENESTRA_TEST_IPC") == "1"
                     and all(shutil.which(x) for x in ("qs", "grim", "matugen")),
                     "opt-in: dedicated Wayland, qs, grim, Matugen and Pillow")
class PolishMatrix(unittest.TestCase):
    def test_styles_modes_edges_and_font_scale(self):
        try:
            from PIL import Image, ImageChops, ImageStat
        except ImportError:
            self.skipTest("Pillow required for full-output pixel checks")
        fixture = display.BarEdgesTests()
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()  # rejects primary display and primary D-Bus
        cfg = json.loads(fixture.config.read_text())
        cfg.update(style="dynamic", hiddenModules=["window","mpris","power","network","layout","sysmon","updates","tray"])
        fixture.config.write_text(json.dumps(cfg))
        shell = Path(fixture.shell).parent
        for name, changes in (("widget-config", dict(clocksEnabled=False, statsEnabled=False)),
                              ("dock-config", dict(enabled=False)),
                              ("ui-style", dict(sheenEnabled=False))):
            defaults = json.loads((shell / (name + ".default.json")).read_text())
            (shell / (name + ".json")).write_text(json.dumps({**defaults, **changes}))
        (shell / "language.json").write_text('{"language":"ru"}')
        display.inject(Path(fixture.shell), "    id: rootShell\n", HOOK)
        out = os.environ.get("FENESTRA_POLISH_FRAMES")
        if out:
            Path(out).mkdir(parents=True, exist_ok=True)
        def read():
            return json.loads(fixture.call("read", target="polishqa"))
        def page(which):
            fixture.call("open", which, target="controlcenter")
            display.until(lambda: fixture.call("pageReady", which), lambda x: x=="true", which)
        with fixture.shell_session():
            # Only deterministic demo surfaces on this display. Each paired
            # capture compares real panel interiors, excluding time and bar.
            small = {}
            for zoom in (1, 1.5):
                fixture.call("inputScale", str(zoom), target="polishqa")
                dark = {}
                for mode in ("dark", "light"):
                    page("colors")
                    def apply():
                        fixture.call("palette", mode, target="polishqa")
                        return read()
                    def palette_ready(s):
                        color = str(s.get("paletteBg","")).lstrip("#")
                        return (s.get("mode")==mode and s.get("palette")=="catppuccin"
                                and s.get("loaded") and not s.get("busy") and len(color)==6
                                and (sum(bytes.fromhex(color)) > 450)==(mode=="light"))
                    display.until(apply, palette_ready, "real palette and persisted mode", timeout=12)
                    page("bar")
                    for style, edge in itertools.product(("classic","material","glass"), display.EDGES):
                        name = f"{mode}-{style}-{edge}-{int(zoom*100)}"
                        with self.subTest(case=name):
                            fixture.call("set", style, target="style")
                            self.assertEqual(fixture.call("clickEdgeTile",edge),"true")
                            def painted():
                                s = read()
                                if (s.get("style"),s.get("mode"),s.get("edge"),s.get("zoom"),s.get("route")) != (style,mode,edge,zoom,"bar"):
                                    return None
                                if min(s["notch"][2:]) < 8: return None
                                width, height = s["dimensions"]
                                pw, ph = s["panel"]
                                x, y, w, h = s["notch"]
                                if edge=="right": x+=width-pw
                                if edge=="bottom": y+=height-ph
                                attached={"top":y,"bottom":height-y-h,"left":x,"right":width-x-w}[edge]
                                if abs(attached)>1: return None
                                data = subprocess.run(["grim","-s","1","-o",s["screen"],"-t","ppm","-"],
                                                      env=fixture.env, capture_output=True, check=True, timeout=8).stdout
                                img = Image.open(io.BytesIO(data)).convert("RGB")
                                self.assertEqual(img.size,(width,height))
                                v = edge in ("left","right")
                                edge_pixel = (0 if edge=="left" else width-1, round(y+h/2)) if v else (round(x+w/2), 0 if edge=="top" else height-1)
                                # In every palette/style the edge center is painted,
                                # and the edge extremities remain the demo wallpaper.
                                bg = (39,56,79)
                                centers = {"top":(width//2,0), "bottom":(width//2,height-1),
                                           "left":(0,height//2), "right":(width-1,height//2)}
                                # grim resamples fractional outputs: the final row/column
                                # can be darker than the solid backdrop. Compare two pixels
                                # on the very same edge, rather than weakening the threshold.
                                refs = {"top":(width//9,0), "bottom":(width//9,height-1),
                                        "left":(0,height//9), "right":(width-1,height//9)}
                                def edge_delta(side, pt):
                                    return max(abs(a-b) for a,b in
                                               zip(img.getpixel(pt),img.getpixel(refs[side])))
                                if edge_delta(edge, edge_pixel) <= 6: return None
                                if (img.getpixel((1,1)) != bg or any(edge_delta(side,pt)>3
                                        for side,pt in centers.items() if side != edge)): return None
                                box=(width//2-120,height//2-100,width//2+120,height//2+100)
                                core=img.crop(box)
                                # Presence of real settings text, not just a painted backdrop.
                                if max(ImageStat.Stat(core).stddev) < 10: return None
                                return img, core
                            img, core = display.until(painted, bool, f"composited pixels {name}")
                            if mode=="dark": dark[(style,edge)] = core
                            else:
                                difference=ImageStat.Stat(ImageChops.difference(core,dark[(style,edge)])).mean
                                self.assertGreater(sum(difference)/3,8, "visible page did not change palette")
                            key = (mode, style, edge)
                            if zoom == 1: small[key] = core
                            else:
                                difference=ImageStat.Stat(ImageChops.difference(core,small[key])).mean
                                self.assertGreater(sum(difference)/3,3, "150% control page unchanged")
                            if out: img.save(Path(out)/(name+".webp"), lossless=True, method=1)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
