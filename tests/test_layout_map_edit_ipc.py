"""Drive the real Layout Studio map on an isolated Quickshell/Wayland display."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import unittest

import test_bar_edges_ipc as display
import test_layout_studio_inspector_ipc as inspector


HOOK = """
    IpcHandler {
        target: "testlayoutedit"
        function pointer(action:string,x:real,y:real): bool {
            const frame = controlCenter.activePage.qaMarker("stats").parent, e = rootShell.studioMouse
            if (action === "down") return e.mousePress(frame,x,y,Qt.LeftButton,Qt.NoModifier,0)
            if (action === "move") return e.mouseMove(frame,x,y,0,Qt.LeftButton,Qt.NoModifier)
            return e.mouseRelease(frame,x,y,Qt.LeftButton,Qt.NoModifier,0)
        }
        function pressEscape(): bool {
            const event = Qt.createQmlObject("import QtTest; TestEvent {}", controlCenter.contentItem)
            try { return event.keyClick(Qt.Key_Escape,Qt.NoModifier,0) } finally { event.destroy() }
        }
        function previewClock(): void {
            clock.precision = SystemClock.Minutes
            WidgetConfig.setClockShowSeconds(false)
        }
        function output(name:string): void { controlCenter.activePage.selectOutput(name) }
        function moduleGeometry(id:string): string {
            const page = controlCenter.activePage, marker = page.qaMarker("bar")
            const original = BarConfig.vertical ? sideRailLoader.item?.itemFor(id) : mainPanel.moduleItems[id]
            function find(item) {
                if (item.modelData === original) return item
                for (const child of item.children) {
                    const match = find(child)
                    if (match) return match
                }
                return null
            }
            const tile = original && find(marker)
            if (!tile) return "[]"
            const rect = tile.mapToItem(marker.parent, 0, 0, tile.width, tile.height)
            return JSON.stringify([rect.x, rect.y, rect.width, rect.height].map(v => v / page.qaRatio()))
        }
        function snap(enabled:bool): void {
            WidgetConfig.setGridSize(32)
            WidgetConfig.setGridSnap(enabled)
        }
        function state(): string {
            const p = controlCenter.activePage
            if (!p?.qaMarker || !p.qaRatio()) return "{}"
            // The page can be fully revealed while the surrounding Control Center is
            // still animating its height. That changes the map projection between the
            // coordinate query and pointer press, or legitimately cancels a held grab.
            const s = {visible:controlCenter.visible,
                       ready:controlCenter.activeLoader?.reveal === 1
                             && p.height === controlCenter.pageAreaHeight,
                       pageHeight:p.height, targetHeight:controlCenter.pageAreaHeight,
                       selected:p.widget, scroll:p.contentY, barEdge:BarConfig.effectivePosition,
                       frame:[p.previewScreen.width*p.qaRatio(),p.previewScreen.height*p.qaRatio()],
                       ratio:p.qaRatio(), snap:WidgetConfig.gridSnap, output:p.previewScreen.name,
                       outputs:Quickshell.screens.map(s => s.name)}
            const pin = p.qaMarker("dock")
            s.projected = [pin.x, pin.y, pin.width, pin.height].map(v => v / p.qaRatio())
            s.dock = [dock.restingX, dock.restingY, dock.dockW, dock.dockH]
            for (const id of ["clock","stats"]) {
                const m = p.qaMarker(id), r = m.bounds, place = m.placement
                const h = m.children.find(c => c.objectName === "layoutMapResizeHandle")
                const hit = h.mapToItem(m.parent,h.width/2,h.height/2)
                s[id] = {active:m.visible, corner:m.gripCorner, handle:[hit.x,hit.y],
                         center:[m.x+m.width/2,m.y+m.height/2],
                         rect:[r.x,r.y,r.width,r.height], anchor:place.anchor, scale:place.requestedScale,
                         dragging:place.dragging,resizing:place.resizing}
            }
            return JSON.stringify(s)
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires a disposable compositor")
class MapEditTests(unittest.TestCase):
    def setUp(self):
        self.live = display.BarEdgesTests()
        self.live.setUp()
        self.addCleanup(self.live.doCleanups)
        shell = Path(self.live.shell)
        display.inject(shell, "    id: rootShell\n", inspector.SHELL_PROBE + HOOK)
        display.inject(shell.parent / "controlcenter/CCLayoutStudioPage.qml",
                       "    id: studio\n", inspector.PAGE_PROBE)
        self.file = shell.with_name("widget-config.json")

    def qa(self, *args):
        return self.live.call(*args, target="testlayoutedit")

    def state(self):
        return json.loads(self.qa("state"))

    def wait(self, pred, name):
        return display.until(self.state, lambda s: s and pred(s), name)

    def start(self):
        self.assertEqual(self.live.call("prepare", target="testlayoutinspector"), "true")
        self.wait(lambda s: s["visible"] and s["ready"] and s["stats"]["active"] and s["stats"]["rect"][2] > 4, "live map")
        self.qa("snap", "true")
        display.until(lambda: json.loads(self.file.read_bytes()) if self.file.exists() else {},
                      lambda j: j.get("gridSnap") and j.get("gridSize")==32, "initial settings")

    def mouse(self, action, point):
        self.assertEqual(self.qa("pointer", action, *(str(round(v)) for v in point)), "true")

    def test_project_live_bar_cells_and_scroll(self):
        def matches(edge, module):
            def projected():
                state = self.live.state()
                cell = state["modules"].get(module)
                if state["edge"] != edge or not cell:
                    return False
                if edge == "right":
                    cell[0] += state["screen"][0] - state["panel"][0]
                elif edge == "bottom":
                    cell[1] += state["screen"][1] - state["panel"][1]
                actual = json.loads(self.qa("moduleGeometry", module))
                return len(actual) == 4 and all(abs(x-y) < 1 for x,y in zip(actual, cell))
            display.until(projected, bool, f"projected {module} on {edge}")

        with self.live.shell_session():
            self.start()
            for edge in ("right", "bottom", "left", "top"):
                self.live.call("configure", edge, "1")
                matches(edge, "clock")
            self.live.call("hideModule", "volume", "true")
            display.until(lambda: self.qa("moduleGeometry", "volume"), lambda v: v == "[]", "hidden module")
            self.live.call("hideModule", "volume", "false")
            self.live.call("configure", "top", "1.5")
            self.live.call("crowded")
            display.until(self.live.state, lambda s: s["overflow"] and s["maxScroll"] > 1, "overflow")
            matches("top", "volume")
            self.live.call("arrow", "1")
            display.until(self.live.state, lambda s: s["scroll"] > 0, "bar scrolled")
            matches("top", "volume")
        self.assertNotRegex(self.live.log.read_text(), "TypeError|ReferenceError|Binding loop")

    def test_drag_panel_and_undo(self):
        dock = self.file.with_name("dock-config.json")
        dock.write_text(json.dumps({**json.loads(dock.read_text()), "enabled": True}))
        with self.live.shell_session():
            self.start()
            state = self.state()
            self.assertGreater(state["dock"][2], 0)
            for projected, actual in zip(state["projected"], state["dock"]):
                self.assertAlmostEqual(projected, actual, delta=.01)
            w, h = state["frame"]
            self.mouse("down", [w/2, 3])
            self.mouse("move", [w-1, h/2])
            self.assertEqual(self.state()["barEdge"], "top")
            self.mouse("up", [w-1, h/2])
            self.wait(lambda d: d["barEdge"] == "right", "drop on right edge")
            self.assertEqual(self.live.call("activateTile", "edit", "undo", target="testlayoutinspector"), "true")
            self.wait(lambda d: d["barEdge"] == "top", "restore original edge")

    def test_drag_snap_preview_commit_and_screen_edge(self):
        with self.live.shell_session():
            self.start()
            baseline = self.file.read_bytes()
            s = self.state()
            click = s["stats"]["center"]
            self.mouse("down", click)
            self.mouse("up", click)
            selected = self.wait(lambda d: d["selected"]=="stats", "selected without a scroll jump")
            self.assertEqual(selected["scroll"], s["scroll"])
            self.assertEqual(self.file.read_bytes(), baseline)

            # A 2-pixel wiggle on the small map is a click, not a jump to the nearest grid line.
            self.mouse("down", click)
            self.mouse("up", [click[0]+1,click[1]+1])
            self.assertEqual(self.state()["stats"]["anchor"], "top-left")
            self.assertEqual(self.file.read_bytes(), baseline)
            destination = [click[0]+65, click[1]+46]
            self.mouse("down", click)
            self.mouse("move", destination)
            held = self.wait(lambda d: d["stats"]["dragging"] and d["stats"]["rect"][:2]!=s["stats"]["rect"][:2], "live drag")
            self.assertEqual(held["stats"]["anchor"], "top-left")
            self.assertEqual(self.file.read_bytes(), baseline)
            self.assertTrue(all(v % 32 == 0 for v in held["stats"]["rect"][:2]))
            self.mouse("up", destination)
            self.wait(lambda d: d["stats"]["anchor"]=="custom" and not d["stats"]["dragging"], "release committed")
            display.until(lambda: json.loads(self.file.read_bytes()), lambda j: j["statsPosition"]=="custom", "saved position")
            self.qa("snap","false")
            self.mouse("down", self.state()["stats"]["center"])
            self.mouse("move", [0,0]); self.mouse("up", [0,0])
            self.wait(lambda d: d["stats"]["rect"][:2]==[0,0], "no reserved edges")
            display.until(lambda: json.loads(self.file.read_bytes()), lambda j: [j["statsX"],j["statsY"]]==[0,0], "saved edge")
            for action, anchor, point in [("undo", "custom", held["stats"]["rect"][:2]),
                                           ("redo", "custom", [0, 0]), ("reset", "top-left", s["stats"]["rect"][:2])]:
                self.assertEqual(self.live.call("activateTile", "edit", action, target="testlayoutinspector"), "true")
                self.wait(lambda d: d["stats"]["anchor"] == anchor and d["stats"]["rect"][:2] == point, action)

    @unittest.skipUnless(os.getenv("SWAYSOCK") and shutil.which("swaymsg"), "needs disposable Sway output management")
    def test_change_output_and_fractional_scale_during_drag(self):
        def sway(*command):
            subprocess.run(["swaymsg", *command],env=self.live.env,check=True,timeout=4,capture_output=True)

        with self.live.shell_session():
            self.start()
            base = self.state()
            initial = self.file.read_bytes()
            output = base["output"]
            sway("create_output")
            multi = self.wait(lambda s: len(s["outputs"]) > len(base["outputs"]), "second output discovered")
            other = next(s for s in multi["outputs"] if s not in base["outputs"])
            pointer = self.state()["clock"]["center"]
            moved = [pointer[0]-27, pointer[1]+24]
            self.mouse("down", pointer)
            self.mouse("move", moved)
            self.wait(lambda s: s["clock"]["dragging"], "held on widget's own monitor")
            self.qa("output", other)
            self.wait(lambda s: s["output"]==other and not s["clock"]["active"] and not s["clock"]["dragging"], "off-output gesture cancelled")
            self.mouse("up", moved)
            self.assertEqual(self.file.read_bytes(), initial)
            self.qa("output",output)
            s = self.wait(lambda s: s["output"]==output and s["clock"]["active"], "back to widget's own output")
            pointer = s["clock"]["center"]
            self.mouse("down", pointer)
            self.mouse("move", [pointer[0]-23, pointer[1]+22])
            self.wait(lambda s: s["clock"]["dragging"], "held before fractional scale switch")
            sway("output",output,"scale","1.25")
            try:
                self.wait(lambda s: s["visible"] and not s["clock"]["dragging"], "fractional scale change cancels")
                self.mouse("up", moved)
                self.assertEqual(self.file.read_bytes(), initial)
            finally:
                sway("output",output,"scale","1")
                sway("output",other,"disable")

    def test_handle_preview_escape_and_release(self):
        with self.live.shell_session():
            self.start()
            baseline = self.file.read_bytes()
            s = self.state()
            clock = s["clock"]
            self.mouse("down", clock["handle"])
            self.wait(lambda d: d["clock"]["resizing"], "real clock handle grabbed")
            dest = [clock["handle"][0]-10, clock["handle"][1]+9] # top-right preset: bottom-left handle
            self.mouse("move", dest)
            active = self.wait(lambda d: d["clock"]["rect"][2]>clock["rect"][2]+4, "resize preview")
            self.assertEqual(active["clock"]["scale"], clock["scale"])
            self.assertEqual(self.file.read_bytes(), baseline)
            if os.environ.get("FENESTRA_TEST_LAYOUT_KEYS") == "1" and shutil.which("wtype"):
                subprocess.run(["wtype","-k","Escape"],env=self.live.env,check=True,timeout=4)
            else:
                self.qa("pressEscape")
            self.wait(lambda d: d["visible"] and not d["clock"]["resizing"] and d["clock"]["rect"]==clock["rect"], "Esc rollback, CC stays open")
            self.mouse("up", dest)
            self.assertEqual(self.file.read_bytes(), baseline)
            self.mouse("down", clock["handle"])
            self.mouse("move", dest)
            self.mouse("up", dest)
            updated = self.wait(lambda d: not d["clock"]["resizing"] and d["clock"]["scale"]>clock["scale"], "one resize committed")
            self.assertEqual(updated["clock"]["anchor"],"top-right")
            display.until(lambda: json.loads(self.file.read_bytes()),lambda j: j["clockScale"]>clock["scale"],"saved scale")
            if os.environ.get("FENESTRA_TEST_LAYOUT_FRAME") and shutil.which("grim"):
                self.qa("previewClock")
                subprocess.run(["grim",os.environ["FENESTRA_TEST_LAYOUT_FRAME"]],env=self.live.env,check=True,timeout=6)


if __name__ == "__main__":
    unittest.main()
