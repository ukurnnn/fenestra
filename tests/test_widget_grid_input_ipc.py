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
        return {rect:[p.resolveX(), p.resolveY(), p.surfaceWidth, p.surfaceHeight],
                safe:[p.leftReserve, p.topReserve, p.width-p.rightReserve, p.height-p.bottomReserve],
                size:[p.width,p.height], dragging: p.gridTestPressed, grid: p.gridInstantiated ?? false}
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
            Theme.sheenEnabled = false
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
        function state(): string {
            return JSON.stringify({edit:WidgetConfig.editMode, visible:WidgetConfig.gridVisible, snap:WidgetConfig.gridSnap,
                step:WidgetConfig.gridSize, edge:BarConfig.position, scale:FontConfig.scale,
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
            display.inject(path, "    id: root\n", "    readonly property bool gridTestPressed: placement.dragging\n")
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

    def drag(self, name, desired, expected):
        before = self.state()[name]
        x, y, w, h = before["rect"]
        # Press the plate, not a resize handle. Input is delivered by QtTest
        # through the QQuickWindow; never call the production drag helpers.
        grip = min(35, w // 2), min(30, h // 2)
        point = [max(1, min(int(bound) - 1, round(d) + g))
                 for d, g, bound in zip(desired, grip, before["size"])]
        old = self.file.read_bytes()
        self.event(name, "down", x + grip[0], y + grip[1])
        try:
            self.wait(lambda s: s[name]["dragging"], f"{name}: press received")
            self.event(name, "move", *point)
            self.wait(lambda s: self.near(s[name]["rect"], expected),
                      f"{name}: expected drag preview {expected}")
            self.assertEqual(self.file.read_bytes(), old, "previews must not write preferences")
        finally:
            self.event(name, "up", *point)
        self.wait(lambda s: not s[name]["dragging"] and self.near(s[name]["rect"], expected),
                  f"{name}: released and committed")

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
                ox, oy, mx, my = p["safe"]
                w, h = p["rect"][2:]
                tx, ty = (.67, .23) if name == "clock" else (.19, .63)
                gx = ox + max(1, math.floor((mx - ox - w) * tx / step)) * step
                gy = oy + max(1, math.floor((my - oy - h) * ty / step)) * step
                self.drag(name, (gx + step * .27, gy + step * .31), (gx, gy))

            s = self.settings(False, False, 48)
            self.assertFalse(s["clock"]["grid"] or s["stats"]["grid"])
            for name in ("clock", "stats"):
                ox, oy = self.state()[name]["safe"][:2]
                dest = (ox + 205, oy + 115) if name == "clock" else (ox + 100, oy + 330)
                self.drag(name, dest, dest)

            self.settings(True, True, 48)
            for name, edge, scale in (("stats", "left", 1.5), ("clock", "bottom", 1)):
                self.qa("edgeScale", edge, str(scale))
                s = self.wait(lambda s: s["edge"] == edge and s["scale"] == scale, "edge and scale updated")
                p = s[name]
                ox, oy, mx, my = p["safe"]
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
