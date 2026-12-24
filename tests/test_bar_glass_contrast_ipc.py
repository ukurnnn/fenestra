"""Measure the actual private Wayland bar backing against a contrasting output."""
import collections
import itertools
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

import test_bar_edges_ipc as bar
from qml_fixture import niri_fixture

HOOK = """
    IpcHandler {
        target: "barcontrastqa"
        function configure(style: string, light: bool, scale: real, edge: string): void {
            Theme.sheenEnabled = false
            Theme.setUiStyle("glass")
            Theme.matugenColors = light
                ? {bg:"#eff1f5",surface:"#e6e9ef",surface1:"#ccd0da",overlay:"#9ca0b0",fg:"#4c4f69",fgMuted:"#5c5f77",accent:"#1e66f5",accent2:"#7287fd"}
                : {bg:"#1e1e2e",surface:"#313244",surface1:"#45475a",overlay:"#6c7086",fg:"#cdd6f4",fgMuted:"#a6adc8",accent:"#89b4fa",accent2:"#b4befe"}
            qaBackdrop.color = light ? "#101421" : "#f7f8fa"
            FontConfig.setScale(scale)
            BarConfig.setStyle(style)
            BarConfig.setPosition(edge)
        }
        function palette(): string {
            return JSON.stringify({ink:String(Theme.fg),bg:String(Theme.bg),style:BarConfig.style,
                renderStyle:Theme.renderStyle})
        }
    }
    PanelWindow {
        id: qaBackdrop
        anchors { top:true; bottom:true; left:true; right:true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "fenestra-qa-backdrop"
        mask: Region {}
        color:"#101421"
    }
"""

def rgb(code):
    return tuple(bytes.fromhex(code.lstrip("#"))[-3:])

def luminance(values):
    def linear(channel):
        v=channel/255
        return v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4
    return sum(weight*linear(v) for weight,v in zip((.2126,.7152,.0722),values))

def contrast(a,b):
    hi,lo=sorted((luminance(a),luminance(b)),reverse=True)
    return (hi+.05)/(lo+.05)

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC")=="1" and shutil.which("grim"),
                     "requires isolated Wayland and grim")
class BarGlassContrastTests(unittest.TestCase):
    def test_readable_both_palettes_all_edges(self):
        try:
            from PIL import Image
        except ImportError:
            self.skipTest("Pillow required for rendered-pixel measurement")
        f=bar.BarEdgesTests()
        self.addCleanup(f.doCleanups)
        f.setUp()
        shell=Path(f.shell).parent
        bar.inject(Path(f.shell),"    id: rootShell\n",HOOK)
        niri_fixture(f.env,Path(f.env["HOME"]))
        (shell/"matugen-colors.json").write_bytes((shell/"matugen-colors.default.json").read_bytes())
        cfg=json.loads(f.config.read_text())
        cfg["hiddenModules"]=["window","mpris","power","network","layout","sysmon","updates","volume"]
        f.config.write_text(json.dumps(cfg))
        for name, changes in (("widget-config", dict(clocksEnabled=False, statsEnabled=False)),
                              ("dock-config", dict(enabled=False))):
            defaults=json.loads((shell/(name+".default.json")).read_text())
            (shell/(name+".json")).write_text(json.dumps({**defaults, **changes}))
        dest=os.getenv("FENESTRA_BAR_CONTRAST_FRAMES")
        if dest: Path(dest).mkdir(parents=True,exist_ok=True)
        ratios=[]
        with tempfile.TemporaryDirectory() as tmp, f.shell_session():
            for style,light,zoom,edge in itertools.product(("islands","dynamic","monolithic","full"),("false","true"),(1,1.5),bar.EDGES):
                case=f"{style}-{light}-{zoom}-{edge}"
                with self.subTest(case=case):
                    f.call("configure",style,light,str(zoom),edge,target="barcontrastqa")
                    def settled():
                        current=f.state()
                        if (current["edge"]!=edge or current["scale"]!=zoom or current["overflow"]
                                or "clock" not in current["modules"]):
                            return None
                        # applyBarLayout reparents the clock between groups while
                        # the layer surface is configuring. Read position again
                        # after a frame, rather than pairing old coords with a new frame.
                        time.sleep(.17)
                        following=f.state()
                        return following if following["edge"]==edge and following["scale"]==zoom \
                            and current["modules"]==following["modules"] and current["panel"]==following["panel"] else None
                    state=bar.until(settled,bool,case)
                    pal=json.loads(f.call("palette",target="barcontrastqa"))
                    self.assertEqual(pal["style"],style)
                    self.assertEqual(pal["renderStyle"],"glass")
                    self.assertNotIn("tray",state["modules"],"empty tray must not paint a narrow capsule")
                    x,y,w,h=state["modules"]["clock"]
                    sw,sh=state["screen"]
                    pw,ph=state["panel"]
                    if edge=="right": x+=sw-pw
                    if edge=="bottom": y+=sh-ph
                    # Give the compositor one frame to commit palette and placement.
                    time.sleep(.15)
                    path=Path(dest or tmp)/(case+".png")
                    subprocess.run(["grim",str(path)],env=f.env,check=True,timeout=6)
                    frame=Image.open(path).convert("RGB")
                    # Most frequent color inside the module is the actual backing,
                    # not a guessed alpha or an anti-aliased glyph sample.
                    crop=frame.crop((round(x+5),round(y+5),round(x+w-5),round(y+h-5)))
                    pixels=crop.get_flattened_data() if hasattr(crop,"get_flattened_data") else crop.getdata()
                    back=collections.Counter(pixels).most_common(1)[0][0]
                    ratio=contrast(rgb(pal["ink"]),back)
                    ratios.append(ratio)
                    self.assertGreaterEqual(ratio,4.5,(case,pal["ink"],back,ratio))
        if ratios:
            print(f"BAR_GLASS_CONTRAST {len(ratios)} frames, worst ratio {min(ratios):.2f}:1")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
