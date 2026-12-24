"""Exercise real Qt Quick press/move/release in isolated widget layer surfaces."""
import json
import math
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display


HOOK = """
    property var gridTestEvent: null
    function gridTestPanel(name) { return name === "clock" ? clockPanel : statsPanel }
    function gridTestRead(p) {
        const a = p.anchorSafeRect
        return {rect:[p.resolveX(), p.resolveY(), p.surfaceWidth, p.surfaceHeight],
                safe:[a.x, a.y, a.x+a.width, a.y+a.height],
                screen:p.screen?.name ?? "", size:[p.width,p.height],
                screenDpr:p.screen?.devicePixelRatio ?? -1, windowDpr:p.devicePixelRatio, dragging: p.gridTestPressed,
                resizing: p.gridTestResizing, grid: p.gridInstantiated ?? false}
    }
    IpcHandler {
        target: "widgetgridqa"
        function input(): bool {
            try { rootShell.gridTestEvent = Qt.createQmlObject('import QtTest; TestEvent {}',rootShell) }
            catch (e) { return false }
            return !!rootShell.gridTestEvent
        }
        function pointer(name: string, action: string, x: int, y: int): bool {
            const item = rootShell.gridTestPanel(name).contentItem, event = rootShell.gridTestEvent
            if (action === "down") return event.mousePress(item,x,y,Qt.LeftButton,Qt.NoModifier,0)
            if (action === "move") return event.mouseMove(item,x,y,0,Qt.LeftButton,Qt.NoModifier)
            return event.mouseRelease(item,x,y,Qt.LeftButton,Qt.NoModifier,0)
        }
        function setup(): void {
            Theme.setUiStyle("material")
            Theme.sheenEnabled = true
            WidgetConfig.setClocksEnabled(true)
            WidgetConfig.setStatsEnabled(true)
            WidgetConfig.setCustomPosition("clock",0.57,0.2)
            WidgetConfig.setCustomPosition("stats",0.09,0.54)
        }
        function edit(v: bool): void { WidgetConfig.setEditMode(v) }
        function settings(visible: bool, snap: bool, size: int): void {
            WidgetConfig.setGridVisible(visible); WidgetConfig.setGridSnap(snap); WidgetConfig.setGridSize(size)
        }
        function edgeScale(edge: string, scale: real): void { BarConfig.setPosition(edge); FontConfig.setScale(scale) }
        function chrome(edge: string): void {
            DockConfig.setEnabled(true); DockConfig.setPosition(edge); BarConfig.setPosition(edge)
        }
        function preset(name: string, corner: string): void {
            if (name === "clock") WidgetConfig.setClockPosition(corner)
            else WidgetConfig.setStatsPosition(corner)
        }
        function state(): string {
            return JSON.stringify({edit:WidgetConfig.editMode, visible:WidgetConfig.gridVisible, snap:WidgetConfig.gridSnap,
                step:WidgetConfig.gridSize, edge:BarConfig.position, dockEdge:DockConfig.effectivePosition, scale:FontConfig.scale,
                savedPlacement: {clockPosition: WidgetConfig.clockPosition, clockX: WidgetConfig.clockX,
                    clockY: WidgetConfig.clockY, clockScale: WidgetConfig.clockScale,
                    statsPosition: WidgetConfig.statsPosition, statsX: WidgetConfig.statsX,
                    statsY: WidgetConfig.statsY, statsScale: WidgetConfig.statsScale},
                clock:rootShell.gridTestRead(clockPanel), stats:rootShell.gridTestRead(statsPanel)})
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class WidgetGridInputTests(unittest.TestCase):
    def setUp(self):
        fixture = self.live = display.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()  # rejects a real login's runtime/bus
        fixture.use_fixture_stream()
        display.inject(Path(fixture.shell), "    id: rootShell\n", HOOK)
        for name in ("ClockPanel", "StatsPanel"):
            path = Path(fixture.shell).parent / "widgets" / (name+".qml")
            display.inject(path, "    id: root\n",
                           "    readonly property bool gridTestPressed: placement.dragging\n"
                           "    readonly property bool gridTestResizing: placement.resizing\n")
        self.file = Path(fixture.shell).with_name("widget-config.json")
        self.file.write_bytes(self.file.with_suffix(".default.json").read_bytes())

    def qa(self, *args):
        return self.live.call(*args, target="widgetgridqa")

    def state(self):
        return json.loads(self.qa("state"))

    def wait(self, pred, name):
        return display.until(self.state, pred, name)

    def start(self):
        self.qa("setup")
        self.wait(lambda s: all(min(s[k]["rect"][2:]) > 50 for k in ("clock","stats")), "both widget surfaces configured")
        if self.qa("input") != "true":
            self.skipTest("QML QtTest module is unavailable")

    def positions(self):
        state = self.state()
        return [state[name]["rect"][:2] for name in ("clock", "stats")]

    def event(self, name, op, x, y):
        self.assertEqual(self.qa("pointer", name, op, str(round(x)), str(round(y))), "true")

    def persisted(self, state):
        # A setter updates QML before its FileView write completes. Wait for
        # both widgets, including normalized positions, then use those exact bytes.
        def matches(raw):
            cfg = json.loads(raw)
            return all(cfg.get(k) == v for k, v in state["savedPlacement"].items())

        return display.until(self.file.read_bytes, matches, "widget placements persisted")

    def drag(self, name, desired, expected):
        state = self.state()
        before = state[name]
        x, y, w, h = before["rect"]
        # Press the plate, not a resize handle. Input is delivered by QtTest
        # through the QQuickWindow; never call the production drag helpers.
        grip = min(35, w // 2), min(30, h // 2)
        point = [max(1, min(int(bound) - 1, round(d) + g))
                 for d, g, bound in zip(desired, grip, before["size"])]
        old = self.persisted(state)
        self.event(name, "down", x + grip[0], y + grip[1])
        try:
            self.wait(lambda s: s[name]["dragging"], f"{name}: press received")
            self.event(name, "move", *point)
            self.wait(lambda s: self.near(s[name]["rect"], expected),
                      f"{name}: expected drag preview {expected}")
            self.assertEqual(self.file.read_bytes(), old, "previews must not write preferences")
        finally:
            self.event(name, "up", *point)
        released = self.wait(lambda s: not s[name]["dragging"] and self.near(s[name]["rect"], expected),
                             f"{name}: released at destination")
        placement = released["savedPlacement"]
        self.assertEqual(placement[name + "Position"], "custom")
        physical = [placement[name + axis] * size for axis, size in zip(("X", "Y"), before["size"])]
        self.assertTrue(self.near(physical, expected), (name, physical, expected))
        self.persisted(released)

    @staticmethod
    def near(rect, xy):
        return all(abs(a - b) <= 1 for a, b in zip(rect, xy))

    def settings(self, visible, snap, step):
        args = str(visible).lower(), str(snap).lower(), str(step)
        self.qa("settings", *args)
        desired = visible, snap, step
        display.until(lambda: json.loads(self.file.read_text()),
                      lambda s: (s.get("gridVisible"), s.get("gridSnap"), s.get("gridSize")) == desired,
                      "grid preferences flushed")
        return self.wait(lambda s: (s.get("visible"), s.get("snap"), s.get("step")) == desired,
                         "grid preferences applied")

    def test_free_resize_keeps_the_opposite_corner_and_persists(self):
        # Exercise the actual corner handles: on a manually placed plate, its
        # opposite corner should stay put while dragging, and after reload.
        def opposite(rect, corner):
            x, y, w, h = rect
            return [x + w if "l" in corner else x, y + h if "t" in corner else y]

        with self.live.shell_session():
            self.start()
            self.qa("edit", "true")
            for name in ("clock", "stats"):
                for corner in ("tl", "tr", "bl", "br"):
                    p = self.state()[name]
                    x, y, w, h = p["rect"]
                    left, top = "l" in corner, "t" in corner
                    grip = (x + (9 if left else w - 9), y + (9 if top else h - 9))
                    # Alternate growing/shrinking so every handle has room.
                    d = 0.13 if corner in ("tl", "bl") else -0.13
                    dest = (grip[0] + (-1 if left else 1) * w * d,
                            grip[1] + (-1 if top else 1) * h * d)
                    fixed = opposite(p["rect"], corner)
                    before = self.persisted(self.state())
                    self.event(name, "down", *grip)
                    try:
                        self.wait(lambda s: s[name]["resizing"], f"{name} {corner}: handle grabbed")
                        self.event(name, "move", *dest)
                        s = self.wait(lambda s: s[name]["rect"][2] != w, f"{name} {corner}: preview changed")
                        rect = s[name]["rect"]
                        self.assertTrue(self.near(opposite(rect, corner), fixed),
                                        (name, corner, p["rect"], rect, fixed))
                        self.assertEqual(self.file.read_bytes(), before, "resize previews are not saved")
                    finally:
                        self.event(name, "up", *dest)
                    self.wait(lambda s: not s[name]["resizing"] and self.near(s[name]["rect"], rect),
                              f"{name} {corner}: saved release position")
            # A very wide card hits the left edge before its pointer reaches
            # the top. Do not slide the stationary corner just to keep growing.
            self.settings(False, False, 32)
            self.drag("clock", (10, 15), (10, 15))
            p = self.state()["clock"]["rect"]
            fixed = opposite(p, "tl")
            self.event("clock", "down", p[0] + 9, p[1] + 9)
            try:
                self.wait(lambda s: s["clock"]["resizing"], "edge: handle grabbed")
                self.event("clock", "move", 1, 2)
                state = self.wait(lambda s: s["clock"]["rect"][2] > p[2], "edge: resized")
                after = state["clock"]["rect"]
                self.assertLessEqual(abs(after[0]), 1, after)
                self.assertTrue(self.near(opposite(after, "tl"), fixed), (after, fixed))
            finally:
                self.event("clock", "up", 1, 2)
            self.wait(lambda s: not s["clock"]["resizing"], "edge: released")
            wanted = {name: self.state()[name]["rect"] for name in ("clock", "stats")}
            self.persisted(self.state())
        with self.live.shell_session():
            self.wait(lambda s: all(all(abs(a-b) <= 1 for a,b in zip(s[name]["rect"], wanted[name]))
                                    for name in wanted), "resized placements survived restart")

    def test_drag_spacing_free_mode_edges_and_persistence(self):
        steps = (16, 24, 32, 48, 64)
        with self.live.shell_session():
            self.start()
            s = self.state()
            self.assertFalse(s["edit"] or s["clock"]["grid"] or s["stats"]["grid"])
            untouched = self.positions()
            for step in steps:
                self.settings(True, True, step)
                self.assertEqual(self.positions(), untouched, "changing pitch is not a placement action")
            self.qa("edit", "true")
            self.wait(lambda s: s["clock"]["grid"] != s["stats"]["grid"],
                      "exactly one edit grid on this output")
            self.assertEqual(self.positions(), untouched, "entering edit mode must not reflow widgets")

            for i, step in enumerate(steps):
                self.settings(True, True, step)
                name = ("clock", "stats")[i % 2]
                # Independent grid math (no dependency on production helpers).
                # Drag deliberately off a grid intersection on both axes.
                p = self.state()[name]
                ox, oy = 0, 0
                mx, my = p["size"]
                w, h = p["rect"][2:]
                tx, ty = (.67, .23) if name == "clock" else (.19, .63)
                gx = ox + max(1, math.floor((mx - ox - w) * tx / step)) * step
                gy = oy + max(1, math.floor((my - oy - h) * ty / step)) * step
                self.drag(name, (gx + step * .27, gy + step * .31), (gx, gy))

            s = self.settings(False, False, 48)
            self.assertFalse(s["clock"]["grid"] or s["stats"]["grid"])
            for name in ("clock", "stats"):
                ox, oy = 0, 0
                dest = (ox + 205, oy + 115) if name == "clock" else (ox + 100, oy + 330)
                self.drag(name, dest, dest)

            self.settings(True, True, 48)
            for name, edge, scale in (("stats", "left", 1.5), ("clock", "bottom", 1)):
                self.qa("edgeScale", edge, str(scale))
                s = self.wait(lambda s: s["edge"] == edge and s["scale"] == scale, "edge and scale updated")
                p = s[name]
                ox, oy = 0, 0
                mx, my = p["size"]
                w, h = p["rect"][2:]
                self.drag(name, (mx - w + 15, my - h + 12), (mx - w, my - h))
                if name == "stats":  # do not obscure the clock for the following interaction
                    y = oy + max(2, math.floor((my - oy - h) * .68 / 48)) * 48
                    self.drag(name, (ox - 10, y), (ox, y))

            self.settings(True, False, 24)
            final = self.positions()
            self.qa("edit", "false")
            self.wait(lambda s: not (s["clock"]["grid"] or s["stats"]["grid"]), "grid gone on edit exit")
            self.assertEqual(self.positions(), final)
            self.assertNotIn("editMode", json.loads(self.file.read_text()))
        with self.live.shell_session():
            s = self.wait(lambda s: s.get("step") == 24 and not s["snap"] and s["visible"],
                          "grid preferences restored after restart")
            self.assertFalse(s["edit"] or s["clock"]["grid"] or s["stats"]["grid"])
            self.assertTrue(all(self.near(rect, xy) for rect, xy in zip(self.positions(), final)))

    def test_manual_placement_reaches_each_edge_without_changing_corner_presets(self):
        with self.live.shell_session():
            self.start()
            self.settings(True, True, 32)
            self.qa("edit", "true")
            for edge in ("top", "bottom", "left", "right"):
                self.qa("chrome", edge)
                self.wait(lambda s: s["edge"] == edge and s["dockEdge"] == edge, "bar and dock moved")
                for name in ("clock", "stats"):
                    p = self.state()[name]
                    sw, sh = p["size"]
                    w, h = p["rect"][2:]
                    left, top, right, bottom = p["safe"]
                    horizontal = edge in ("top", "bottom")
                    first = name == "clock"
                    # Legacy presets remain clear of the chrome, unlike manual placement.
                    corner = (edge + ("-left" if first else "-right") if horizontal
                              else ("top-" if first else "bottom-") + edge)
                    self.qa("preset", name, corner)
                    anchor = (left if corner.endswith("left") else right - w,
                              top if corner.startswith("top") else bottom - h)
                    anchored = self.wait(lambda s: s["savedPlacement"][name + "Position"] == corner
                                         and self.near(s[name]["rect"], anchor), "anchored preset respects chrome")
                    self.persisted(anchored)
                    fraction = .22 if first else .70
                    if horizontal:
                        x = 32 * round((sw - w) * fraction / 32)
                        destination = (x, 0 if edge == "top" else sh - h)
                    else:
                        y = 32 * round((sh - h) * fraction / 32)
                        destination = (0 if edge == "left" else sw - w, y)
                    self.drag(name, destination, destination)
                    self.assertFalse(display.within(self.state()[name]["rect"],
                                                    [left, top, right - left, bottom - top]))
                # A bar/dock move must not relocate either cached manual placement.
                old = self.positions()
                self.qa("chrome", display.OPPOSITE[edge])
                self.wait(lambda s: s["edge"] == display.OPPOSITE[edge], "chrome switched")
                for actual, expected in zip(self.positions(), old):
                    self.assertTrue(self.near(actual, expected), (actual, expected))
        with self.live.shell_session():
            for actual, expected in zip(self.positions(), old):
                self.assertTrue(self.near(actual, expected), "manual edge positions survived restart")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
