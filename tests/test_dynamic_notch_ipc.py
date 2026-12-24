"""Verify the painted notch, not just its layer-shell anchors, on a private output."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import unittest

import test_bar_edges_ipc as bar


BACKDROP = bytes.fromhex("b30977")

PROBE = """
    IpcHandler {
        target: "testnotch"
        function select(edge: string, family: string): void {
            Theme.sheenEnabled = false
            Theme.setUiStyle(family)
            BarConfig.setStyle("dynamic")
            BarConfig.setPosition(edge)
        }
        function mediaPopup(): string {
            playerPopup.visible = true
            const a = playerPopup.triggerItem
            const p = playerPopup.contentItem.children.find(c => c instanceof BarPopupSurface)
            if (!a || !a.visible || !p || !p.parent.width) return "{}"
            const origin = a.mapToItem(mainPanel.contentItem, a.width / 2, a.height / 2)
            const edge = BarConfig.position, inset = BarConfig.panelThickness + 8
            const x = edge === "left" ? inset : edge === "right" ? p.parent.width - p.width - inset
                : Math.max(8, Math.min(p.parent.width - p.width - 8, origin.x - p.width / 2))
            const y = edge === "top" ? inset : edge === "bottom" ? p.parent.height - p.height - inset
                : Math.max(8, Math.min(p.parent.height - p.height - 8, origin.y - p.height / 2))
            return JSON.stringify({actual: [p.x, p.y], expected: [x, y]})
        }
        function crowd(): void {
            const count = 10 + Math.ceil(Math.max(mainPanel.screen.width, mainPanel.screen.height) / 12)
            NiriService.allWorkspaces = Array.from({length: count}, (_, i) =>
                ({id: i+1, idx: i+1, output: mainPanel.screen.name, is_active: i === 0}))
        }
        function scrollEnd(): void {
            if (BarConfig.vertical) {
                const f = sideRailLoader.item.children.find(c => c.contentY !== undefined)
                f.contentY = f.contentHeight - f.height
            } else overflowFlick.contentX = overflowFlick.contentWidth - overflowFlick.width
        }
        function view(): string {
            const n = BarConfig.vertical ? sideRailLoader.item?.notchItem
                : mainPanel.horizontalOverflow ? overflowBackground : dynamicBar
            if (!n || !n.visible || !n.width || !n.height) return "{}"
            const paint = n.children[0], r = mainPanel.itemRect(n)
            const scroller = BarConfig.vertical ? sideRailLoader.item.children.find(c => c.contentY !== undefined) : overflowFlick
            const scroll = BarConfig.vertical ? scroller.contentY : scroller.contentX
            const limit = BarConfig.vertical ? scroller.contentHeight - scroller.height : scroller.contentWidth - scroller.width
            return JSON.stringify({scroll, limit, edge: n.attachedEdge, family: Theme.renderStyle,
                angle: paint.rotation, shader: paint.shaderActive, output: mainPanel.screen.name,
                screen: [mainPanel.screen.width, mainPanel.screen.height],
                panel: [mainPanel.width, mainPanel.height], rect: [r.x, r.y, r.width, r.height]})
        }
    }
    PanelWindow {
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "fenestra-test-solid-background"
        mask: Region {}
        color: "#%s"
    }
""" % BACKDROP.hex()


def frame(output, env):
    data = subprocess.run(["grim", "-s", "1", "-o", output, "-t", "ppm", "-"], env=env,
                          capture_output=True, check=True, timeout=5).stdout
    header = re.match(rb"P6\s+(\d+)\s+(\d+)\s+255\s", data)
    if not header:
        raise AssertionError("grim did not return a binary RGB frame")
    w, h = map(int, header.groups())
    pixels = memoryview(data)[header.end():]
    if len(pixels) != w*h*3:
        raise AssertionError("incomplete frame")
    return w, h, lambda x, y: tuple(pixels[3*(y*w+x):3*(y*w+x+1)])


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1" and shutil.which("grim"),
                     "requires private Wayland compositor and grim")
class DynamicNotchTests(unittest.TestCase):
    def setUp(self):
        self.fixture = bar.BarEdgesTests()
        self.addCleanup(self.fixture.doCleanups)
        self.fixture.setUp()  # refuses to start on the primary login display
        self.fixture.use_fixture_stream()
        shell = Path(self.fixture.shell).parent
        bar.inject(Path(self.fixture.shell), "    id: rootShell\n", PROBE)
        # Keep the contour compact and the private output free of other surfaces.
        settings = json.loads(self.fixture.config.read_text())
        settings["hiddenModules"] = ["window", "mpris", "power", "network", "layout", "sysmon", "updates", "tray"]
        self.fixture.config.write_text(json.dumps(settings))
        for filename, changes in (("widget-config", {"clocksEnabled": False, "statsEnabled": False}),
                                  ("dock-config", {"enabled": False})):
            cfg = json.loads((shell / (filename + ".default.json")).read_text())
            (shell / (filename + ".json")).write_text(json.dumps(dict(cfg, **changes)))

    def check_frame(self, view, compact=True):
        edge = view["edge"]
        sw, sh, pix = frame(view["output"], self.fixture.env)
        self.assertEqual([sw, sh], view["screen"], "test needs an unscaled logical capture")
        pw, ph = view["panel"]
        x, y, w, h = view["rect"]
        vertical = edge in ("left", "right")
        if compact:
            self.assertLess(h if vertical else w, sh if vertical else sw, "fixture should fit compactly")
        else:
            self.assertAlmostEqual(h if vertical else w, sh if vertical else sw, delta=1)
        if not vertical:
            self.assertEqual(h, 40, "switching edges must not stretch the horizontal notch")
        if edge == "right":
            x += sw - pw
        if edge == "bottom":
            y += sh - ph
        self.assertAlmostEqual({"top": y, "left": x, "right": sw-x-w, "bottom": sh-y-h}[edge], 0, delta=0.6)
        self.assertAlmostEqual((y+h/2) if vertical else (x+w/2), (sh if vertical else sw)/2, delta=1)
        self.assertEqual(view["angle"], {"top": 0, "bottom": 180, "left": -90, "right": 90}[edge])

        def point(u, v):
            if edge == "top": return int(x+u), int(y+v)
            if edge == "bottom": return int(x+u), int(y+h-1-v)
            if edge == "left": return int(x+v), int(y+u)
            return int(x+w-1-v), int(y+u)

        bg = pix(sw//2, sh//2)
        self.assertLessEqual(max(abs(c-b) for c, b in zip(bg, BACKDROP)), 6,
                             f"Private backdrop is obscured at screen center: {bg}, expected {tuple(BACKDROP)}")
        depth = w if vertical else h
        length = h if vertical else w
        for u, v, filled in ((length//2, 0, True), (length//2, depth+2, False),
                             (8, 1, True), (2, 6, False), (14, depth-2, False),
                             (35, depth-2, True)):
            px, py = point(u, v)
            self.assertTrue(0 <= px < sw and 0 <= py < sh, (view, px, py))
            pixel = pix(px, py)
            self.assertEqual(max(abs(c-b) for c, b in zip(pixel, bg)) > 6, filled,
                             (edge, view["family"], u, v, pixel, bg, view))
        return True

    def test_painted_and_attached_on_each_edge(self):
        t = self.fixture
        with t.shell_session():
            for family in ("material", "glass", "classic"):
                for edge in bar.EDGES:
                    with self.subTest(family=family, edge=edge):
                        t.call("select", edge, family, target="testnotch")

                        def check():
                            v = json.loads(t.call("view", target="testnotch"))
                            if v.get("edge") != edge or v.get("family") != family:
                                return False
                            try:
                                return self.check_frame(v)
                            except AssertionError as exc:
                                self.last_mismatch = exc
                                return False

                        try:
                            bar.until(check, bool, f"{edge} painted {family} contour", timeout=5)
                        except AssertionError:
                            if getattr(self, "last_mismatch", None):
                                raise self.last_mismatch
                            raise
                        self.last_mismatch = None

    def test_scrolling_moves_modules_but_not_the_contour(self):
        t = self.fixture
        with t.shell_session():
            for edge in bar.EDGES:
                with self.subTest(edge=edge):
                    t.call("select", edge, "material", target="testnotch")
                    t.call("crowd", target="testnotch")
                    read = lambda: json.loads(t.call("view", target="testnotch"))
                    before = bar.until(read, lambda v: v.get("edge") == edge and v.get("limit", 0) > 2
                                       and (v["rect"][3] == v["screen"][1] if edge in ("left", "right")
                                            else v["rect"][2] == v["screen"][0]), "crowded notch")
                    t.call("scrollEnd", target="testnotch")
                    after = bar.until(read, lambda v: v.get("scroll", 0) > 1 and
                                      abs(v["scroll"]-v["limit"]) < 1, "end reachable")
                    self.assertEqual(before["rect"], after["rect"])
                    self.check_frame(after, compact=False)

    def test_media_popup_stays_with_its_upright_module(self):
        t = self.fixture
        with t.shell_session():
            t.call("hideModule", "mpris", "false")
            for edge in bar.EDGES:
                with self.subTest(edge=edge):
                    t.call("select", edge, "material", target="testnotch")
                    bar.until(t.state, lambda v: v["edge"] == edge and "mpris" in v["modules"], "media tile")
                    bar.until(lambda: json.loads(t.call("mediaPopup", target="testnotch")),
                              lambda v: v.get("actual") is not None and all(abs(a-e) <= 1 for a, e in
                              zip(v["actual"], v["expected"])), "media popup anchored to visible tile")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
