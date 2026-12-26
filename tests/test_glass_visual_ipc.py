"""Actual Wayland composition checks; no wallpaper capture or Pillow dependency.

The synthetic pattern is a second client. A normal app window must visibly
change behind Settings. Sway tests composition/readability, not refraction.
Only an explicitly provisioned isolated Niri-glass test may claim native
support (see docs/LIQUID_GLASS_QA.md).
"""
import contextlib
import itertools
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import time
import unittest

import test_bar_edges_ipc as display

ROOT = Path(__file__).resolve().parent
OPT_IN = os.environ.get("FENESTRA_TEST_GLASS_VISUAL") == "1"
NATIVE = os.environ.get("FENESTRA_TEST_NATIVE_GLASS") == "1"

# The hooks inspect real controls and suppress only glyph painting for one
# screenshot, preserving their geometry and all backing layers.
HELPERS = """
    property var opticalHidden: []
    function opticalLabels(item, rootItem, result) {
        if (!item || !item.visible || item.opacity < .95) return
        if (item instanceof Text && item.text !== "" && item.font.pixelSize >= 10 && item.paintedWidth > 5
                && item.paintedHeight > 5 && item.width > 5 && item.height > 5) {
            const w = Math.min(item.paintedWidth, item.width)
            const h = Math.min(item.paintedHeight, item.height)
            const x = item.horizontalAlignment === Text.AlignHCenter ? (item.width-w)/2
                : item.horizontalAlignment === Text.AlignRight ? item.width-w : 0
            const y = item.verticalAlignment === Text.AlignVCenter ? (item.height-h)/2
                : item.verticalAlignment === Text.AlignBottom ? item.height-h : 0
            const r = item.mapToItem(rootItem, x, y, w, h)
            const rgb = item.color
            result.push({ text:String(item.text), rect:[r.x,r.y,r.width,r.height],
                ink:[Math.round(rgb.r*255),Math.round(rgb.g*255),Math.round(rgb.b*255)],
                alpha:rgb.a, size:item.font.pixelSize })
            opticalHidden.push([item, item.opacity])
        }
        for (const child of item.children) opticalLabels(child, rootItem, result)
    }
    function opticalSetHidden(on) {
        if (on) for (const pair of opticalHidden) pair[0].opacity = 0
        else {
            for (const pair of opticalHidden) pair[0].opacity = pair[1]
            opticalHidden = []
        }
    }
"""

BAR_HOOK = HELPERS + """
    PanelWindow {
        id: opticalNativeProbe
        visible: false
        color: "transparent"
        anchors { top: true; left: true }
        margins { top: 100; left: 140 }
        implicitWidth: 420; implicitHeight: 280
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}
        Component.onCompleted: opticalNativeProbe.WlrLayershell.namespace = "fenestra-liquid-glass-v2-r24"
    }
    // Two control markers: a real fullscreen app must hide ordinary Top,
    // while Overlay must still stay above the promoted lens backdrop.
    PanelWindow {
        id: opticalTopSentinel
        visible: false
        color: "#ff00ff"
        anchors { top: true; left: true }
        margins { top: 40; left: 40 }
        implicitWidth: 32; implicitHeight: 32
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}
        Component.onCompleted: opticalTopSentinel.WlrLayershell.namespace = "fenestra-qa-ordinary-top-sentinel"
    }
    PanelWindow {
        id: opticalOverlaySentinel
        visible: false
        color: "#00ff88"
        anchors { top: true; left: true }
        margins { top: 180; left: 300 }
        implicitWidth: 28; implicitHeight: 28
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}
        Component.onCompleted: opticalOverlaySentinel.WlrLayershell.namespace = "fenestra-qa-overlay-sentinel"
    }
    // A native-looking namespace alone must not elevate a non-passive
    // layer. Deliberately omit the mask: null means full surface input.
    PanelWindow {
        id: opticalNonPassiveProbe
        visible: false
        color: "transparent"
        anchors { top: true; left: true }
        margins { top: 180; left: 620 }
        implicitWidth: 100; implicitHeight: 90
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        Component.onCompleted: opticalNonPassiveProbe.WlrLayershell.namespace = "fenestra-liquid-glass-v2-r12"
    }
    IpcHandler {
        target: "opticalQA"
        function probe(on: bool): void { opticalNativeProbe.visible = on }
        function probeNonPassive(on: bool): void { opticalNonPassiveProbe.visible = on }
        function probeSentinels(on: bool): void {
            opticalTopSentinel.visible = on
            opticalOverlaySentinel.visible = on
        }
        function configure(style: string, light: bool, scale: real, edge: string): void {
            Theme.setUiStyle(style)
            Theme.setMotionProfile("reduced")
            Theme.setSheenEnabled(true)
            Theme.matugenColors = light
                ? {bg:"#eff1f5",surface:"#e6e9ef",surface1:"#ccd0da",overlay:"#9ca0b0",
                    fg:"#4c4f69",fgMuted:"#5c5f77",accent:"#1e66f5",accent2:"#7287fd"}
                : {bg:"#1e1e2e",surface:"#313244",surface1:"#45475a",overlay:"#6c7086",
                    fg:"#cdd6f4",fgMuted:"#a6adc8",accent:"#89b4fa",accent2:"#b4befe"}
            FontConfig.setScale(scale)
            BarConfig.setPosition(edge)
            BarConfig.setStyle("islands")
        }
        function setBarStyle(style: string): void { BarConfig.setStyle(style) }
        function barVisible(on: bool): void { mainPanel.visible = on }
        function snapshot(): string {
            return JSON.stringify({ style:Theme.renderStyle, reduced:Theme.motionReduced,
                enter:Theme.motionEnter, scale:FontConfig.scale, themeBg:String(Theme.bg),
                barStyle:BarConfig.style, nativeSettings:Theme.controlCenterRefraction,
                quiet:NotificationService.dnd, banners:NotificationService.popups.length })
        }
        function maskClock(): string {
            opticalSetHidden(false)
            const item = sideRailLoader.item?.itemFor("clock") ?? mainPanel.moduleItems.clock
            const labels = []
            opticalLabels(item, mainPanel.contentItem, labels)
            const box = mainPanel.itemRect(item)
            opticalSetHidden(true)
            // Measure the exact same item and coordinate space as its labels;
            // this is not the compositor-global screenshot offset.
            return JSON.stringify({labels, module:[box.x,box.y,box.width,box.height]})
        }
        function restoreClock(): void { opticalSetHidden(false) }
    }
"""

SETTINGS_HOOK = HELPERS + """
    IpcHandler {
        target: "opticalSettingsQA"
        function state(): string {
            return JSON.stringify({mapped:root.visible, ready:panel.opacity >= .99 && panel.scale >= .99
                && root.activePage && root.activePage.width > 0,
                window:[root.width,root.height], panel:[panel.x,panel.y,panel.width,panel.height],
                page:root.currentPage})
        }
        function maskHeader(): string {
            opticalSetHidden(false)
            const labels = []
            opticalLabels(headerRow.children[0], root.contentItem, labels)
            opticalSetHidden(true)
            return JSON.stringify(labels)
        }
        function restoreHeader(): void { opticalSetHidden(false) }
    }
"""

def rgb_luminance(values):
    def linear(channel):
        v = channel / 255
        return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4
    return sum(weight * linear(v) for weight, v in zip((.2126, .7152, .0722), values))


def contrast(a, b):
    hi, lo = sorted((rgb_luminance(a), rgb_luminance(b)), reverse=True)
    return (hi + .05) / (lo + .05)


class Ppm:
    """grim -s 1 -t ppm output is pixel-addressable in logical coordinates."""
    def __init__(self, raw):
        fmt, size, maximum, self.data = raw.split(b"\n", 3)
        if fmt != b"P6" or maximum != b"255":
            raise ValueError("unexpected grim PPM format")
        self.width, self.height = map(int, size.split())
        if len(self.data) != 3 * self.width * self.height:
            raise ValueError("truncated screenshot")

    def pixel(self, x, y):
        if not (0 <= x < self.width and 0 <= y < self.height):
            raise ValueError(f"sampling outside screenshot: {x}, {y}")
        i = (int(y) * self.width + int(x)) * 3
        return self.data[i:i+3]

    def sample(self, rect):
        x, y, w, h = rect
        x0, y0 = max(0, round(x) + 2), max(0, round(y) + 2)
        x1, y1 = min(self.width, round(x+w)-2), min(self.height, round(y+h)-2)
        return [self.pixel(xx, yy) for yy in range(y0, y1, 2)
                for xx in range(x0, x1, 2)]


def correlation(a, b):
    """Mean-free normalized correlation; independent of brightness/tint/blur amplitude."""
    ma, mb = sum(a)/len(a), sum(b)/len(b)
    ap, bp = [v-ma for v in a], [v-mb for v in b]
    aa, bb = sum(v*v for v in ap), sum(v*v for v in bp)
    return sum(x*y for x,y in zip(ap,bp))/math.sqrt(aa*bb) if aa and bb else 0.


def directional_shift(reference, effect, rect, maximum=12):
    """Find edge-normal offset from a phase-differential stripe response.

    The reference and effect are each pairs of frames whose independent app
    inverts its luminance pattern. Static lens paint/tint cancels out; the
    spatial shift must improve over zero-offset correlation, not merely
    brighten, dim, or blur the pattern. Opposite edges must bend oppositely.
    """
    x,y,w,h = rect
    def profile(pair, dy):
        return [sum((pair[0].pixel(xx,yy+dy)[0]-pair[1].pixel(xx,yy+dy)[0])
                    for xx in range(x,x+w,4))/len(range(x,x+w,4))
                for yy in range(y,y+h)]
    rendered=profile(effect,0)
    scores={i:correlation(rendered,profile(reference,i)) for i in range(-maximum,maximum+1)}
    best=max(scores,key=lambda i:(scores[i],-abs(i)))
    return best,scores[best],scores[best]-scores[0]


def worst_text_ratio(frame, label, offset=(0, 0)):
    x, y, w, h = label["rect"]
    colors = frame.sample((x+offset[0], y+offset[1], w, h))
    if not colors:
        raise AssertionError(f"empty glyph backing: {label}")
    # Tolerate a handful of unexpectedly overlaid edge anti-alias pixels, but
    # not a localized bright checker square under an otherwise dark backing.
    fg, alpha = label["ink"], label["alpha"]
    def rendered(bg):
        return tuple(round(alpha*a+(1-alpha)*b) for a,b in zip(fg,bg))
    ratios = sorted(contrast(rendered(c), c) for c in colors)
    return ratios[int(len(ratios) * .05)]


class OpticalPixelTests(unittest.TestCase):
    def test_refraction_measure_rejects_unshifted_pattern(self):
        def ramp(shift=0, invert=False, attenuate=1):
            values=[]
            for y in range(100):
                v=int(128+100*attenuate*math.sin((y+shift)*math.pi/24)*(-1 if invert else 1))
                values.extend([v,v,v]*8)
            return Ppm(b"P6\n8 100\n255\n"+bytes(values))
        reference=(ramp(),ramp(invert=True))
        moved=(ramp(5,attenuate=.4),ramp(5,True,.4))
        dimmed=(ramp(0,attenuate=.4),ramp(0,True,.4))
        self.assertEqual(directional_shift(reference,moved,(0,20,8,28))[0],5)
        self.assertEqual(directional_shift(reference,dimmed,(0,20,8,28))[0],0)

    def test_ppm_and_local_contrast(self):
        data = bytes([0,0,0] * 100 + [255,255,255] * 100)
        frame = Ppm(b"P6\n20 10\n255\n" + data)
        self.assertEqual(frame.pixel(0,0), bytes((0,0,0)))
        self.assertEqual(frame.pixel(19,9), bytes((255,255,255)))
        self.assertAlmostEqual(contrast((255,255,255),(0,0,0)),21)
        label = dict(rect=(0,0,20,10), ink=[255,255,255], alpha=1)
        # A global mode/average would not catch bright text on part of a pattern.
        self.assertEqual(worst_text_ratio(frame,label),1)


@unittest.skipUnless((OPT_IN or NATIVE) and shutil.which("qs") and shutil.which("grim"),
                     "opt in on isolated Wayland: FENESTRA_TEST_GLASS_VISUAL=1")
class GlassVisualTests(unittest.TestCase):
    def setUp(self):
        self.f = display.BarEdgesTests()
        self.f.setUp()
        self.addCleanup(self.f.doCleanups)
        shell = Path(self.f.shell).parent
        display.inject(shell/"shell.qml", "    id: rootShell\n", BAR_HOOK)
        display.inject(shell/"ControlCenter.qml", "    id: root\n", SETTINGS_HOOK)
        if NATIVE:
            # Never spoof success by a fake niri executable or FENESTRA flag.
            runtime = Path(self.f.env["XDG_RUNTIME_DIR"]).resolve()
            socket = Path(self.f.env.get("NIRI_SOCKET", "")).resolve()
            self.assertEqual(socket.parent, runtime, "native test requires the private real compositor socket")
            reply = subprocess.check_output(["niri","msg","--json","version"], env=self.f.env, text=True, timeout=5)
            self.assertIn("fenestra-liquid-glass-v2", reply)
        else:
            self.f.use_fixture_stream()
        (shell/"matugen-colors.json").write_bytes((shell/"matugen-colors.default.json").read_bytes())
        # The isolated shell runs on deliberately absent optional services.
        # Use the real persisted DND setting in its private HOME; dependency
        # banners are unrelated foreground occlusion and can invalidate
        # phase/contrast samples when they overlap the lens or witness.
        notifications=json.loads((shell/"notification-config.default.json").read_text())
        notifications.update(manualDnd=True, scheduleEnabled=False, allowUrgent=False)
        (shell/"notification-config.json").write_text(json.dumps(notifications))
        cfg = json.loads(self.f.config.read_text())
        cfg["hiddenModules"] = ["window","mpris","power","network","layout","sysmon","updates","volume"]
        self.f.config.write_text(json.dumps(cfg))
        for name, changes in (("widget-config", dict(clocksEnabled=False,statsEnabled=False)),
                              ("dock-config", dict(enabled=False))):
            defaults=json.loads((shell/(name+".default.json")).read_text())
            (shell/(name+".json")).write_text(json.dumps({**defaults,**changes}))
        # Independent config root, process and IPC address; this scene is
        # never imported by the production shell.
        witness = Path(self.f.env["HOME"])/"witness"
        witness.mkdir()
        self.witness = str(witness/"shell.qml")
        shutil.copyfile(ROOT/"glass-visual-backdrop.qml", self.witness)
        self.frames = os.environ.get("FENESTRA_GLASS_VISUAL_FRAMES")
        if self.frames:
            self.frames=Path(self.frames)
            self.frames.mkdir(parents=True,exist_ok=True)

    def call(self,*args,target="opticalQA"):
        return self.f.call(*args,target=target)

    def witness_call(self,*args, check=True):
        reply=subprocess.run(["qs","ipc","-p",self.witness,"call","opticalWitness",*args],
                             env=self.f.env,capture_output=True,text=True,timeout=4)
        if check:
            self.assertEqual(reply.returncode,0,reply.stderr)
        return reply.stdout.strip()

    @contextlib.contextmanager
    def witness_session(self):
        proc=subprocess.Popen(["qs","-p",self.witness],env=self.f.env,
                              stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
        try:
            def ready():
                if proc.poll() is not None:
                    self.fail(proc.stdout.read())
                return self.witness_call("state",check=False)
            display.until(ready,lambda x:x.startswith("{"),"independent pattern startup",timeout=10)
            yield
        finally:
            proc.terminate()
            try: proc.communicate(timeout=4)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.communicate()

    def wait_clean_scene(self):
        display.until(lambda:json.loads(self.call("snapshot")),
                      lambda state:state["quiet"] and state["banners"]==0,
                      "private DND active, no synthetic dependency banners")

    def wait_maximized_witness(self):
        # The first configure may still report the requested implicit size
        # until the app has actually received a toplevel configure. Wait for
        # matching dimensions and verify via changed pixels below as well.
        def fills_output(state):
            w,h=state["window"]
            dw,dh=state["display"]
            return state["shown"] and min(dw,dh)>200 and .90*dw<=w<=dw+2 and .85*dh<=h<=dh+2
        witness=display.until(lambda:json.loads(self.witness_call("state")),
                              fills_output,"ordinary witness fills isolated output",timeout=10)
        time.sleep(.20)
        self.assertTrue(fills_output(json.loads(self.witness_call("state"))),witness)
        return witness

    def frame(self, name=None, delay=.19):
        # Wait for the compositor presentation after IPC setter completed.
        time.sleep(delay)
        raw=subprocess.check_output(["grim","-s","1","-t","ppm","-"],
                                    env=self.f.env,timeout=6)
        if self.frames and name:
            (self.frames/(name+".ppm")).write_bytes(raw)
        return Ppm(raw)

    def assert_labels(self, frame, labels, offset, case):
        self.assertTrue(labels, f"{case}: no visible label geometry")
        for label in labels:
            # Main labels must survive worst local background. Icon fonts can
            # be fallback/tofu; small monochrome symbols use 3:1.
            text = label["text"]
            icon = len(text.strip()) <= 2 and any(ord(c)>0xE000 for c in text)
            target=3 if icon else 4.5
            ratio=worst_text_ratio(frame,label,offset)
            self.assertGreaterEqual(ratio,target,(case,text,ratio,target,label))
        return min(worst_text_ratio(frame,l,offset) for l in labels)

    def check_bar_case(self, edge, light, zoom, style):
        prefix="bar" if style=="islands" else f"bar-{style}"
        case=f"{prefix}-{edge}-{'light' if light else 'dark'}-{zoom}"
        with self.subTest(case=case):
            self.witness_call("configure",str(int(light)),"false")
            self.call("configure","glass",str(light).lower(),str(zoom),edge)
            if style!="islands":
                self.call("setBarStyle",style)
            def settled():
                state=self.f.state()
                props=json.loads(self.call("snapshot"))
                if (state["edge"]!=edge or state["scale"]!=zoom or not state["shown"]
                        or "clock" not in state["modules"]
                        or state["rail"]!=(edge in ("left","right"))
                        or props["barStyle"]!=style):
                    return None
                # A switch into Full changes layer height. Wait for the
                # compositor configure, not merely the style setter, before
                # computing screenshot-global offsets on the bottom edge.
                if edge in ("top","bottom") and state["panel"][1]!=(44 if style=="full" else 52):
                    return None
                time.sleep(.08)
                confirmed=self.f.state()
                if (state["panel"]!=confirmed["panel"]
                        or state["modules"]!=confirmed["modules"]):
                    return None
                return confirmed,props
            state,props=display.until(settled,bool,case)
            sw,sh=state["screen"]; pw,ph=state["panel"]
            offset=(sw-pw if edge=="right" else 0,sh-ph if edge=="bottom" else 0)
            self.assertTrue(props["reduced"] and props["enter"]==0 and props["style"]=="glass",props)
            self.frame(case+"-shown") if self.frames else None
            probe=json.loads(self.call("maskClock"))
            try:
                frame=self.frame(case+"-backing")
                # A font's current ink may not occupy every row in its line
                # box. Do not let coincidental ascender/descender padding
                # conceal a real overflow onto the background. At 150% the
                # old 40px clock shell put its upper two lines outside the
                # plate even though this particular fallback glyph fit.
                self.assertTrue(probe["labels"],f"{case}: no visible clock labels")
                for label in probe["labels"]:
                    box=probe["module"]
                    # At large horizontal scale specifically protect a
                    # 2px interior guard band from font fallback ascenders.
                    if zoom==1.5 and style=="islands" and edge in ("top","bottom"):
                        x,y,w,h=box
                        box=[x+2,y+2,w-4,h-4]
                    self.assertTrue(display.within(label["rect"],box,epsilon=.5),
                        (case,"clock label outside its backing",label,box))
                ratio=self.assert_labels(frame,probe["labels"],offset,case)
                print(f"{case}: local contrast {ratio:.2f}:1")
            finally:
                self.call("restoreClock")

    def test_patterned_bar_four_edges_and_scales(self):
        with self.witness_session(), self.f.shell_session():
            self.wait_clean_scene()
            # 16 original cases: four edges, two palettes, two font scales.
            for edge, light, zoom in itertools.product(display.EDGES,(False,True),(1,1.5)):
                self.check_bar_case(edge,light,zoom,"islands")
            # The failure at high font scale was a line-box overflow, not an
            # opacity problem. Exercise every other horizontal bar style on
            # both edges and palettes at the problematic scale as well.
            for style,edge,light in itertools.product(("full","monolithic","dynamic"),
                                                       ("top","bottom"),(False,True)):
                self.check_bar_case(edge,light,1.5,style)
            # Restore the final original case so the style round-trip
            # compares the same geometry, not two different bar modes.
            self.call("configure","glass","true","1.5","right")
            baseline=display.until(self.f.state,
                lambda s:s["edge"]=="right" and s["scale"]==1.5 and s["rail"] and "clock" in s["modules"],
                "round-trip baseline")["modules"]["clock"]
            for style in ("classic","material","glass"):
                self.call("configure",style,"true","1.5","right")
                state=display.until(self.f.state,lambda s:s["edge"]=="right" and s["rail"] and "clock" in s["modules"],style)
                self.assertTrue(display.within(state["modules"]["clock"],[0,0,*state["panel"]]),state)
                self.assertEqual(json.loads(self.call("snapshot"))["style"],style)
                if self.frames:
                    self.frame("style-"+style)
            self.assertEqual(self.f.state()["modules"]["clock"],baseline,"glass round-trip moved clock")

    def test_settings_real_independent_window_and_local_contrast(self):
        with self.witness_session(), self.f.shell_session():
            self.wait_clean_scene()
            self.call("configure","glass","false","1","top")
            self.call("barVisible","false")
            self.witness_call("configure","0","true")
            self.wait_maximized_witness()
            app0=self.frame("app-before-phase-0")
            self.witness_call("configure","1","true")
            app1=self.frame("app-before-phase-1")
            # Both are screenshots of a standalone ordinary window, not a
            # same-scene swatch. Opening Settings must not freeze/replace it.
            samples=[(x,y) for y in range(app0.height//4,app0.height*3//4,17)
                     for x in range(app0.width//4,app0.width*3//4,17)]
            changed=sum(app0.pixel(x,y)!=app1.pixel(x,y) for x,y in samples)
            self.assertGreater(changed,len(samples)*.7,"witness failed to repaint")
            self.call("open","network",target="controlcenter")
            state=lambda:json.loads(self.call("state",target="opticalSettingsQA"))
            panel=display.until(state,lambda s:s["mapped"] and s["ready"],"Settings")
            self.assertTrue(display.within(panel["panel"],[0,0,*panel["window"]]),panel)
            self.assertEqual(panel["window"],[app0.width,app0.height],
                             "bar reservation or output scaling changed Settings origin")
            for light in (False,True):
                shown_frames=[]
                self.call("configure","glass",str(light).lower(),"1.5" if light else "1","top")
                for phase in (0,1):
                    case=f"settings-{'light' if light else 'dark'}-{phase}"
                    self.witness_call("configure",str(phase),"true")
                    shown_frames.append(self.frame(case+"-shown"))
                    labels=json.loads(self.call("maskHeader",target="opticalSettingsQA"))
                    try:
                        frame=self.frame(case+"-backing")
                        self.assert_labels(frame,labels,(0,0),case)
                    finally:
                        self.call("restoreHeader",target="opticalSettingsQA")
                # Verify the independent app is still repainting right beside
                # the mapped Settings panel, not a baked image behind it.
                state_now=state()
                x,y,w,h=state_now["panel"]
                border=[(xx,yy) for yy in range(24,app0.height-24,19)
                        for xx in range(24,app0.width-24,19)
                        if (xx < x-4 or xx >= x+w+4 or yy < y-4 or yy >= y+h+4)
                        and app0.pixel(xx,yy)!=app1.pixel(xx,yy)]
                # Count only coordinates where the actual application changed
                # before Settings opened; the background layer stays frozen
                # while the normal window is mapped.
                self.assertGreater(len(border),8,"need visible application beside Settings")
                self.assertGreater(sum(shown_frames[0].pixel(xx,yy)!=shown_frames[1].pixel(xx,yy)
                                      for xx,yy in border),len(border)*.5)
            if NATIVE:
                # The real running server validated above must actually enable
                # Settings native glass, not merely offer a protocol/version.
                self.assertTrue(json.loads(self.call("snapshot"))["nativeSettings"])
                layers=subprocess.check_output(["niri","msg","--json","layers"],env=self.f.env,
                                               text=True,timeout=5)
                self.assertIn("fenestra-liquid-glass-v2-r",layers)
            self.assertNotRegex(self.f.log.read_text(),r"TypeError|ReferenceError|Binding loop")

    @unittest.skipUnless(NATIVE, "requires verified private Niri-glass v2 compositor")
    def test_native_lens_bends_live_window_detail(self):
        # The bare probe requests the exact same native layer namespace as
        # Fenestra. Its mask is empty and it has no QML texture/shader or any
        # visible paint at all: optical shifts can only come from the compositor.
        with self.witness_session(), self.f.shell_session():
            self.wait_clean_scene()
            self.call("barVisible","false")
            self.witness_call("optical","true")
            self.witness_call("configure","0","true")
            self.wait_maximized_witness()
            captured=[]
            for enabled in (False,True):
                self.call("probe",str(enabled).lower())
                frames=[]
                for phase in (0,1):
                    self.witness_call("configure",str(phase),"true")
                    frames.append(self.frame(f"native-probe-{enabled}-{phase}"))
                captured.append(tuple(frames))
            reference,effect = captured
            self.assert_native_edge_displacement(reference,effect)

    def assert_native_click_through(self, frame):
        from wayland_pointer import VirtualPointer

        def state():
            return json.loads(self.witness_call("state"))

        # Deliver an actual Wayland button event, not an IPC callback on
        # the recipient. This point is inside the lens and clear of Overlay.
        before = state()["presses"]
        with contextlib.closing(VirtualPointer()) as pointer:
            pointer.click(400, 260, frame.width, frame.height)
            after = display.until(state, lambda s: s["presses"] > before, "app click under lens")
        self.assertEqual(after["presses"], before + 1)
        for actual, expected in zip(after["click"], (400, 260)):
            self.assertAlmostEqual(actual, expected, delta=2)

    def assert_outside_unchanged(self, original, effect, rect):
        x, y, w, h = rect
        self.assertEqual((original.width, original.height), (effect.width, effect.height))
        # Compare whole row spans, including the pixels adjacent to each
        # boundary. grim omits the pointer, so no cursor exclusion is needed.
        stride = 3 * original.width
        for row in range(original.height):
            start = row * stride
            spans = ((0, 3*x), (3*(x+w), stride)) if y <= row < y+h else ((0, stride),)
            for left, right in spans:
                if original.data[start+left:start+right] != effect.data[start+left:start+right]:
                    self.fail(f"unexpected damage outside lens {rect} on row {row} ({left//3}..{right//3})")

    def assert_native_edge_displacement(self, reference, effect, label=""):
        self.assertGreaterEqual(reference[0].width, 800)
        self.assertGreaterEqual(reference[0].height, 500)
        # Known exact 420x280 panel, 24px corner radius: sample straight
        # top and bottom edge bands, clear of the curved corners. First
        # prove that the *unrefracted* independent app actually supplies a
        # changing stripe in essentially every sample column; a static
        # half-tiled backdrop or compositor startup overlay cannot pass.
        top_rect=(180,105,340,20)
        bottom_rect=(180,355,340,20)
        for x,y,w,h in (top_rect,bottom_rect):
            spans=[]
            for xx in range(x,x+w,4):
                diffs=[reference[0].pixel(xx,yy)[0]-reference[1].pixel(xx,yy)[0]
                       for yy in range(y-4,y+h+4)]
                spans.append(max(diffs)-min(diffs))
            valid=sum(span>=64 for span in spans)
            self.assertGreaterEqual(valid,.95*len(spans),
                ("native reference lacks live stripe detail across band",x,y,valid,len(spans)))
        top = directional_shift(reference,effect,top_rect)
        bottom = directional_shift(reference,effect,bottom_rect)
        print(label + "native edge-normal shifts (pixel, correlation, improvement):",top,bottom)
        self.assertGreaterEqual(abs(top[0]),2,top)
        self.assertGreaterEqual(abs(bottom[0]),2,bottom)
        self.assertLess(top[0]*bottom[0],0,(top,bottom))
        self.assertGreater(top[1],.75,top)
        self.assertGreater(bottom[1],.75,bottom)
        self.assertGreater(top[2],.01,top)
        self.assertGreater(bottom[2],.01,bottom)


    @unittest.skipUnless(NATIVE, "requires verified private Niri-glass v2 compositor")
    def test_native_lens_bends_live_fullscreen_window_without_reordering_top(self):
        # setUp verifies the private compositor socket/version. Do not send an
        # action through a global login socket or assume maximization means
        # fullscreen: the ordinary Top sentinel must actually disappear.
        with self.witness_session(), self.f.shell_session():
            self.wait_clean_scene()
            self.call("barVisible","false")
            self.witness_call("optical","true")
            self.witness_call("configure","0","true")
            self.wait_maximized_witness()
            self.call("probeSentinels","true")

            def marker(frame, point, rgb):
                return all(abs(a-b)<=2 for a,b in zip(frame.pixel(*point),rgb))

            top_point=(56,56)
            overlay_point=(314,194)
            top_color=(255,0,255)
            overlay_color=(0,255,136)
            display.until(lambda:self.frame(),
                lambda frame:marker(frame,top_point,top_color)
                    and marker(frame,overlay_point,overlay_color),
                "ordinary Top and Overlay sentinels visible before fullscreen",timeout=10)
            windows=json.loads(subprocess.check_output(["niri","msg","--json","windows"],
                env=self.f.env,text=True,timeout=5))
            witness=[w for w in windows if w.get("title")=="Fenestra independent optical witness"]
            self.assertEqual(len(witness),1,windows)
            self.assertFalse(witness[0].get("is_floating"),witness)
            target=str(witness[0]["id"])
            subprocess.run(["niri","msg","action","fullscreen-window","--id",target],
                env=self.f.env,check=True,capture_output=True,text=True,timeout=5)

            def stationary_fullscreen():
                frame=self.frame()
                # During the transition Top is still rendered above the
                # workspace. Its disappearance confirms the actual stationary
                # fullscreen render-above-Top branch, not merely 100% geometry.
                state=json.loads(self.witness_call("state"))
                exact=state["shown"] and all(abs(a-b)<=2 for a,b in zip(state["window"],state["display"]))
                if exact and not marker(frame,top_point,top_color) and marker(frame,overlay_point,overlay_color):
                    return frame
                return None

            before=display.until(stationary_fullscreen,bool,"actual stationary fullscreen hides ordinary Top",timeout=12)
            self.call("probeNonPassive","true")
            def nonpassive_mapped():
                layers=json.loads(subprocess.check_output(["niri","msg","--json","layers"],
                    env=self.f.env,text=True,timeout=5))
                return any(l.get("namespace")=="fenestra-liquid-glass-v2-r12" for l in layers)
            display.until(nonpassive_mapped,bool,"native-looking input-active layer mapped",timeout=10)
            nonpassive=self.frame("native-fullscreen-nonpassive")
            area=[(x,y) for x in range(630,710,10) for y in range(190,260,5)]
            self.assertEqual([before.pixel(*p) for p in area],[nonpassive.pixel(*p) for p in area],
                "input-active native-looking namespace was incorrectly elevated")
            self.call("probeNonPassive","false")
            display.until(nonpassive_mapped,lambda shown:not shown,"input-active layer removed",timeout=10)
            captured=[]
            for enabled in (False,True):
                self.call("probe",str(enabled).lower())
                frames=[]
                for phase in (0,1):
                    self.witness_call("configure",str(phase),"true")
                    frame=self.frame(f"native-fullscreen-probe-{enabled}-{phase}")
                    self.assertFalse(marker(frame,top_point,top_color),"ordinary Top promoted above fullscreen")
                    self.assertTrue(marker(frame,overlay_point,overlay_color),"lens rendered above Overlay marker")
                    frames.append(frame)
                captured.append(tuple(frames))
            reference,effect=captured
            self.assert_native_edge_displacement(reference,effect,"fullscreen ")
            # Promotion is render-only and must preserve a single passive Top
            # surface, not turn it into an input-bearing Overlay or duplicate
            # the layer. The patched Rust pass partition checks render-once as
            # well; this verifies its external layer shape and unmapping.
            layers=json.loads(subprocess.check_output(["niri","msg","--json","layers"],
                env=self.f.env,text=True,timeout=5))
            lenses=[l for l in layers if l.get("namespace")=="fenestra-liquid-glass-v2-r24"]
            self.assertEqual(len(lenses),1,layers)
            self.assertEqual(lenses[0].get("layer"),"Top",lenses)
            self.assertEqual(lenses[0].get("keyboard_interactivity"),"None",lenses)
            # Same phase, untouched pixels outside the exact 420x280 lens.
            for original, refracted in zip(reference, effect):
                self.assert_outside_unchanged(original, refracted, (140, 100, 420, 280))
            self.assert_native_click_through(effect[1])
            self.call("probe","false")
            cleared=self.frame("native-fullscreen-probe-unmapped")
            inside=[(x,y) for x in range(180,520,20) for y in (105,110,120,355,365,374)]
            self.assertEqual([reference[1].pixel(*p) for p in inside],
                [cleared.pixel(*p) for p in inside],"native effect did not disappear on unmap")
            subprocess.run(["niri","msg","action","fullscreen-window","--id",target],
                env=self.f.env,check=True,capture_output=True,text=True,timeout=5)
            display.until(lambda:self.frame(),lambda frame:marker(frame,top_point,top_color),
                          "ordinary Top restored after leaving fullscreen",timeout=12)
            self.call("probeSentinels","false")
            self.wait_maximized_witness()
            # Reuse the same surface after the transition. A stale capture
            # or a missed normal pass must not pass on the restored desktop.
            restored = []
            for enabled in (False, True):
                self.call("probe", str(enabled).lower())
                frames = []
                for phase in (0, 1):
                    self.witness_call("configure", str(phase), "true")
                    frames.append(self.frame(f"native-restored-{enabled}-{phase}"))
                restored.append(frames)
            self.assert_native_edge_displacement(*restored, "restored ")

    @unittest.skipUnless(NATIVE, "requires verified private Niri-glass v2 compositor")
    def test_native_output_edge_drag_and_repaint(self):
        from native_edge_checks import check_edges
        check_edges(self)

    @unittest.skipUnless(NATIVE, "requires verified private Niri-glass v2 compositor")
    def test_native_floating_window_repaint(self):
        from native_edge_checks import check_floating
        check_floating(self)

    def test_settings_bottom_edge_drag(self):
        from settings_drag import check_settings_drag
        check_settings_drag(self, native=NATIVE)
