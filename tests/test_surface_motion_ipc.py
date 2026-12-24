"""Real Widgets page and dock reveal transitions on a private compositor."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display
from test_desktop_stats_ipc import SYNTHETIC

PANEL_HOOK = """
    function motionFrame() {
        return {shown: root.shown, visible: root.visible, progress: presence.progress,
            moving: presence.running, opacity: surface.opacity, scale: surface.scale,
            rect: [surface.x,surface.y,surface.width,surface.height], output: [root.width,root.height], mask: !!root.mask.item}
    }
"""
DOCK_HOOK = """
    function motionFrame() {
        return {shown: root.revealed, visible: root.visible, progress: root.revealProgress,
            moving: revealAnimation.running, opacity: dockSurface.opacity, scale: dockSurface.scale,
            rect: [dockSurface.x,dockSurface.y,dockSurface.width,dockSurface.height],
            mask: root.revealed }
    }
"""
SHELL_HOOK = """
    function surfaceMotionFrame(kind) {
        return kind === "clocks" ? clockPanel.motionFrame()
            : kind === "stats" ? statsPanel.motionFrame() : dock.motionFrame()
    }
    function surfaceMotionToggle(kind) {
        if (kind === "dock") {
            dock.cancelHide()
            dock.revealed = !dock.revealed
            return true
        }
        const nav = controlCenter.activePage?.gridNavigation
        if (controlCenter.currentPage !== "widgets" || !nav) return false
        const group = nav.groups.find(g => g.objectName === "widget-visibility")
        if (!group) return false
        const row = nav.rows.find(r => r.group === group)
        const tile = Array.from({length:group.count}, (_,i) => group.itemAt(i)).find(i => i.modelData === kind)
        if (!row || !tile) return false
        controlCenter.navZone = "content"
        controlCenter.contentFocusIndex = row.first + tile.index
        controlCenter.activateFocused()
        return true
    }
    property var trace: []
    property string traceKind: ""
    property bool traceDone: false
    property int traceTicks: 0
    property string nextAction: ""
    Timer {
        id: motionSample
        interval: 12; repeat: true
        onTriggered: {
            rootShell.trace.push(rootShell.surfaceMotionFrame(rootShell.traceKind))
            ++rootShell.traceTicks
            if (rootShell.traceTicks === 4) {
                if (rootShell.nextAction === "reverse") rootShell.surfaceMotionToggle(rootShell.traceKind)
                else if (rootShell.nextAction === "disable") Theme.sheenEnabled = false
                else if (rootShell.nextAction === "edit") WidgetConfig.setEditMode(true)
            }
            if (rootShell.traceTicks >= 45) { stop(); rootShell.traceDone = true }
        }
    }
    IpcHandler {
        target: "surfacemotionqa"
        function configure(edge: string): void {
            Theme.setUiStyle("material")
            WidgetConfig.setEditMode(false)
            DockConfig.setEnabled(true)
            DockConfig.setPosition(edge)
            dock.cancelHide()
        }
        function motion(on: bool): void { Theme.sheenEnabled = on }
        function edit(on: bool): void { WidgetConfig.setEditMode(on) }
        function inspect(kind: string): string { return JSON.stringify(rootShell.surfaceMotionFrame(kind)) }
        function toggle(kind: string): bool { return rootShell.surfaceMotionToggle(kind) }
        function begin(kind: string, action: string): bool {
            rootShell.traceKind = kind; rootShell.traceTicks = 0
            rootShell.trace = [rootShell.surfaceMotionFrame(kind)]
            rootShell.traceDone = false; rootShell.nextAction = action
            if (!rootShell.surfaceMotionToggle(kind)) return false
            rootShell.trace.push(rootShell.surfaceMotionFrame(kind))
            motionSample.restart()
            return true
        }
        function frames(): string { return JSON.stringify({done:rootShell.traceDone,frames:rootShell.trace}) }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class SurfaceMotionTests(unittest.TestCase):
    def test_reverse_disable_and_edit_preserve_geometry(self):
        fixture = display.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        fixture.use_fixture_stream()
        shell = Path(fixture.shell).parent
        for name, changes in (("ui-style", {"uiStyle":"material", "sheenEnabled":False}),
                              ("widget-config", {"clocksEnabled":False, "statsEnabled":False}),
                              ("dock-config", {"enabled":True})):
            data = json.loads((shell / (name + ".default.json")).read_text())
            (shell / (name + ".json")).write_text(json.dumps({**data, **changes}))
        (shell / "SystemStats.qml").write_text(SYNTHETIC)
        for name in ("ClockPanel", "StatsPanel"):
            display.inject(shell / "widgets" / (name + ".qml"), "    id: root\n", PANEL_HOOK)
        display.inject(shell / "Dock.qml", "    id: root\n", DOCK_HOOK)
        display.inject(Path(fixture.shell), "    id: rootShell\n", SHELL_HOOK)

        def call(*args): return fixture.call(*args, target="surfacemotionqa")
        def state(kind): return json.loads(call("inspect",kind))
        def settled(kind, shown):
            def matches(s):
                return s["shown"] == shown and not s["moving"] and s["progress"] == int(shown)
            return display.until(lambda:state(kind), matches, kind+" settled")
        def sequence(kind, action):
            self.assertEqual(call("begin",kind,action),"true")
            result = display.until(lambda:json.loads(call("frames")), lambda f:f["done"], kind+" trace")
            return result["frames"]
        def partial(seq):
            return any(f["moving"] and 0.01 < f["progress"] < .99 for f in seq)

        with fixture.shell_session():
            fixture.call("open","widgets",target="controlcenter")
            for kind in ("clocks","stats","dock"):
                with self.subTest(kind=kind):
                    call("configure","bottom")
                    call("motion","true")
                    hidden = settled(kind,False)
                    entry = sequence(kind,"none")
                    self.assertTrue(partial(entry),entry)
                    self.assertEqual(entry[-1]["progress"],1)
                    self.assertEqual(entry[-1]["scale"],1)
                    if kind != "dock":
                        # The hidden layer initially has no Wayland configure.
                        # Once mapped, its geometry must not follow paint progress.
                        mapped = [f for f in entry if f["visible"] and f["output"] == entry[-1]["output"]]
                        self.assertGreater(len(mapped), 2)
                        self.assertTrue(all(f["rect"] == entry[-1]["rect"] for f in mapped), mapped)
                    exit_seq = sequence(kind,"none")
                    self.assertTrue(partial(exit_seq),exit_seq)
                    self.assertEqual(exit_seq[-1]["progress"],0)
                    self.assertFalse(exit_seq[-1]["mask"])
                    if kind != "dock":
                        self.assertTrue(any(f["visible"] and not f["shown"] and f["moving"] for f in exit_seq))
                        self.assertFalse(exit_seq[-1]["visible"])
                    reverse = sequence(kind,"reverse")
                    self.assertTrue(partial(reverse),reverse)
                    self.assertEqual(settled(kind,False)["opacity"],0)
                    disabled = sequence(kind,"disable")
                    self.assertTrue(partial(disabled),disabled)
                    snap = settled(kind,True)
                    self.assertEqual(snap["opacity"],1)
                    self.assertEqual(snap["scale"],1)
                    self.assertEqual(call("toggle",kind),"true")
                    snap = settled(kind,False)
                    self.assertEqual(snap["opacity"],0)
                    if kind != "dock":
                        call("motion","true")
                        editing = sequence(kind,"edit")
                        self.assertTrue(partial(editing),editing)
                        self.assertEqual(settled(kind,True)["scale"],1)
                        # Editing is immediate: hit testing never follows the
                        # decorative scale and there is no animation to steal input.
                        self.assertEqual(call("toggle",kind),"true")
                        self.assertFalse(settled(kind,False)["visible"])
                        call("edit","false")
            # Reveal in each orientation with no animation of the track geometry.
            for edge in ("left","right","top"):
                call("configure",edge); call("motion","true")
                settled("dock",False)
                seq = sequence("dock","reverse")
                self.assertTrue(partial(seq))
                self.assertEqual(settled("dock",False)["opacity"],0)
        self.assertNotRegex(fixture.log.read_text(),
            r"(?:WidgetPresence|WidgetFaceLoader|ClockPanel|StatsPanel|Dock)\.qml:\d+:.*(?:Error|Binding loop|Cannot assign|undefined)")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
