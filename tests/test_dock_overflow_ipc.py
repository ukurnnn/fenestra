"""Large pin sets must remain clickable at all four edges on a private display."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as bar


SHELL_HOOK = """
    IpcHandler {
        target: "pinqa"
        function select(edge: string, barEdge: string): void {
            Theme.sheenEnabled = false
            BarConfig.setPosition(barEdge)
            DockConfig.setPosition(edge)
        }
        function reveal(): void { dock.revealed = true; dock.cancelHide() }
        function state(): string { return JSON.stringify(dock.pinState()) }
        function roll(amount: int): void { dock.rollPins(amount) }
        function clickLast(): void { dock.clickLastPin() }
        function dragLast(): void { dock.dragLastPin() }
        function shrink(): void { DockConfig.pinnedApps = DockConfig.pinnedApps.slice(0,2); DockConfig.save() }
    }
"""
DOCK_HOOK = """
    property var pointer: null
    Component.onCompleted: {
        // QtTest is not a runtime dependency. CI without it still checks geometry.
        try { pointer = Qt.createQmlObject('import QtTest; TestEvent {}', root) } catch (e) {}
    }
    function pinState() {
        function bounds(item) {
            const r = root.itemRect(item)
            return [r.x, r.y, r.width, r.height]
        }
        return { visible: visible, revealed: revealed, pointer: !!pointer, edge: normalizedEdge, bar: BarConfig.effectivePosition,
                 usable: [leftReserve, topReserve, width-leftReserve-rightReserve, height-topReserve-bottomReserve],
                 surface: bounds(dockSurface), strip: bounds(stripMouse), count: dockIcons.count,
                 first: dockIcons.count ? bounds(dockIcons.itemAt(0)) : [],
                 last: dockIcons.count ? bounds(dockIcons.itemAt(dockIcons.count-1)) : [] }
    }
    function rollPins(amount) {
        pointer.mouseWheel(dockSurface, dockSurface.width/2, dockSurface.height/2, 0, Qt.NoModifier, 0, amount, 0)
    }
    function dragLastPin() {
        const last = dockIcons.itemAt(dockIcons.count - 1), step = root.iconCellSize + root.iconGap
        const p = last.mapToItem(root.contentItem, last.width/2, last.height/2)
        pointer.mousePress(root.contentItem, p.x, p.y, Qt.LeftButton, Qt.NoModifier, 0)
        for (const n of [0.35, 1, 2])
            pointer.mouseMove(root.contentItem, p.x-(vertical?0:n*step), p.y-(vertical?n*step:0), 0, Qt.LeftButton, Qt.NoModifier)
        pointer.mouseRelease(root.contentItem, p.x-(vertical?0:2*step), p.y-(vertical?2*step:0), Qt.LeftButton, Qt.NoModifier, 0)
    }
    function clickLastPin() {
        const last = dockIcons.itemAt(dockIcons.count - 1)
        pointer.mouseClick(last, last.width/2, last.height/2, Qt.LeftButton, Qt.NoModifier, 0)
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class DockOverflowTests(unittest.TestCase):
    def setUp(self):
        fixture = bar.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()  # refuses to attach to the user's desktop
        shell = Path(fixture.shell).parent
        bar.inject(Path(fixture.shell), "    id: rootShell\n", SHELL_HOOK)
        bar.inject(shell / "Dock.qml", "    id: root\n", DOCK_HOOK)
        home = Path(fixture.env["HOME"])
        apps = Path(fixture.env["XDG_DATA_HOME"]) / "applications"
        apps.mkdir(parents=True, exist_ok=True)
        pins = [f"fenestra-qa-pin-{i:03}.desktop" for i in range(64)]
        marker = home / "picked-last-pin"
        for i, pin in enumerate(pins):
            target = marker if pin == pins[-1] else home / "picked-other-pin"
            (apps / pin).write_text(f"[Desktop Entry]\nType=Application\nName=QA pin {i}\n"
                                    f"Exec=/usr/bin/touch {target}\nTerminal=false\n")
        config = json.loads((shell / "dock-config.default.json").read_text())
        (shell / "dock-config.json").write_text(json.dumps(dict(config, enabled=True, pinnedApps=pins, iconSize=56)))
        self.fixture, self.pins, self.marker = fixture, pins, marker
        self.config = shell / "dock-config.json"

    def call(self, *args):
        return self.fixture.call(*args, target="pinqa")

    def state(self):
        return json.loads(self.call("state"))

    def select(self, edge):
        bar_edge = "top" if edge in ("left", "right") else "left"
        self.call("select", edge, bar_edge)
        self.call("reveal")
        return bar.until(self.state, lambda q: q["edge"] == edge and q["bar"] == bar_edge and q["revealed"]
                         and q["count"] == len(self.pins) and min(q["surface"][2:]) > 50, "dock aligned")

    def test_large_dock_stays_inside_usable_output(self):
        with self.fixture.shell_session():
            for edge in bar.EDGES:
                with self.subTest(edge=edge):
                    self.select(edge)
                    bar.until(self.state, lambda q: all(bar.within(q[key], q["usable"]) for key in ("surface", "strip")),
                              "both surfaces fit without touching the bar")

    def test_pin_wheel_click_and_reorder_at_scroll_end(self):
        with self.fixture.shell_session():
            if not self.select("top")["pointer"]:
                self.skipTest("QtTest required for synthetic pointer input")
            for edge in bar.EDGES:
                with self.subTest(edge=edge):
                    self.select(edge)
                    # Feed ordinary vertical mouse-wheel notches into the visible surface,
                    # not a direct assignment to a Flickable or a synthetic click signal.
                    self.call("roll", "12000")
                    bar.until(self.state, lambda q: bar.within(q["first"], q["surface"]), "first pin reachable")
                    self.call("roll", "-12000")
                    bar.until(self.state, lambda q: bar.within(q["last"], q["surface"]), "last pin reachable")
                    self.call("clickLast")
                    bar.until(self.marker.is_file, bool, "last desktop entry actually launched")
                    self.marker.unlink()
                    self.assertFalse((self.marker.parent / "picked-other-pin").exists())
            self.call("dragLast")
            bar.until(lambda: json.loads(self.config.read_text())["pinnedApps"],
                      lambda pins: pins[-3] == self.pins[-1], "dragging the last visible pin reorders it")
            self.call("shrink")
            bar.until(self.state, lambda q: q["count"] == 2 and q["surface"][3] < 180
                      and all(bar.within(q[key], q["surface"]) for key in ("first", "last")),
                      "short dock regains its natural size and both hit targets")
