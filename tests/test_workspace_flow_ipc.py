"""Observe the shared selection surface while real QML reacts to Niri events."""
import itertools
import json
import os
from pathlib import Path
import unittest
import test_bar_edges_ipc as display

HOOK = '''
    property var flowFrames: []
    property double flowStarted: 0
    property bool flowFinished: false
    function selectionFlow() {
        function find(node) {
            if (!node) return null
            if (node instanceof WorkspaceFlow) return node
            for (const child of node.children) { const result = find(child); if (result) return result }
            return null
        }
        return find(BarConfig.vertical ? sideRailLoader.item?.itemFor("workspaces") : wsIsland)
    }
    function flowState() {
        const f = selectionFlow()
        return f ? { key:f.targetKey, ready:f.hasTarget, moving:f.moving, start:f.actualStart,
            end:f.actualEnd, targetStart:f.targetStart, targetEnd:f.targetEnd, stretch:f.stretch,
            vertical:f.vertical, variant:f.variant, motion:Theme.motionEnabled } : {}
    }
    Timer {
        id: flowSampler
        interval: 12; repeat: true
        onTriggered: {
            rootShell.flowFrames.push(rootShell.flowState())
            if (Date.now() - rootShell.flowStarted >= 460) { stop(); rootShell.flowFinished = true }
        }
    }
    IpcHandler {
        target: "workspaceflowqa"
        function setup(edge: string, style: string): void {
            Theme.sheenEnabled = false
            Theme.setUiStyle("material")
            BarConfig.setPosition(edge)
            BarConfig.setWorkspaceStyle(style)
            const out = mainPanel.screen?.name ?? ""
            NiriService.handleNiriEvent({WorkspacesChanged:{workspaces:[
                {id:701,idx:1,is_active:true,output:out}, {id:702,idx:2,output:out},
                {id:703,idx:3,output:out}, {id:704,idx:4,output:out}]}})
        }
        function sample(): string { return JSON.stringify(rootShell.flowState()) }
        function motion(on: bool): void { Theme.sheenEnabled = on }
        function activate(id: int): void {
            NiriService.handleNiriEvent({WorkspaceActivated:{id:id,focused:true}})
        }
        function begin(id: int): void {
            rootShell.flowFrames = [rootShell.flowState()]
            rootShell.flowStarted = Date.now(); rootShell.flowFinished = false
            flowSampler.restart()
            activate(id)
        }
        function frames(): string { return JSON.stringify({done:rootShell.flowFinished,frames:rootShell.flowFrames}) }
    }
'''


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class WorkspaceFlowTests(unittest.TestCase):
    def test_selection_reuses_surface_and_moves_across_all_styles_and_edges(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        shell.use_fixture_stream()
        display.inject(Path(shell.shell), "    id: rootShell\n", HOOK)
        def call(*args):
            return shell.call(*args, target="workspaceflowqa")
        def state():
            return json.loads(call("sample"))
        def frames():
            return json.loads(call("frames"))
        with shell.shell_session():
            for edge, style in itertools.product(display.EDGES, ("pills", "beads", "tabs")):
                with self.subTest(edge=edge, style=style):
                    call("setup", edge, style)
                    initial = display.until(state, lambda s: s.get("key") == "701" and s.get("ready")
                                            and s.get("variant") == style and s.get("vertical") == (edge in ("left", "right"))
                                            and not s.get("moving"), "first selection")
                    call("motion", "true")
                    call("begin", "704")
                    seq = display.until(frames, lambda s: s["done"], "animation samples")["frames"]
                    final = display.until(state, lambda s: s.get("key") == "704" and not s.get("moving"), "settled selection")
                    self.assertGreater(final["start"], initial["start"] + 10)
                    self.assertAlmostEqual(final["start"], final["targetStart"], delta=0.5)
                    self.assertAlmostEqual(final["end"], final["targetEnd"], delta=0.5)
                    self.assertTrue(any(f.get("moving") and initial["start"] + 1 < f.get("start", 0) < final["start"] - 1 for f in seq), seq)
                    self.assertTrue(any(f.get("moving") and f["stretch"] > f["targetEnd"]-f["targetStart"] + 0.5 for f in seq), seq)
                    self.assertTrue(all(f["stretch"] <= max(1, (f["targetEnd"]-f["targetStart"])*1.65) + 0.1 for f in seq if f.get("ready")))
                    call("motion", "false")
                    call("activate", "701")
                    snap = display.until(state, lambda s: s.get("key") == "701", "reduced motion selection")
                    self.assertFalse(snap["moving"])
                    self.assertAlmostEqual(snap["start"], snap["targetStart"], delta=0.5)
            # Change direction before the first destination settles; no reset to the old cell.
            call("setup", "top", "pills")
            display.until(state, lambda s: s.get("key") == "701" and s.get("ready") and not s.get("vertical"), "rapid setup")
            call("motion", "true")
            call("begin", "704")
            display.until(state, lambda s: s.get("key") == "704" and s.get("moving"), "first transition")
            call("activate", "702")
            redirected = display.until(state, lambda s: s.get("key") == "702" and not s.get("moving"), "redirected transition")
            self.assertAlmostEqual(redirected["start"], redirected["targetStart"], delta=0.5)
            call("begin", "701")
            back = display.until(frames, lambda s: s["done"], "reverse animation")["frames"]
            self.assertTrue(any(f.get("moving") and f.get("start", 0) < redirected["start"] - 1 for f in back), back)
            call("begin", "704")
            display.until(state, lambda s: s.get("key") == "704" and s.get("moving"), "before disabling motion")
            call("motion", "false")
            snap = display.until(state, lambda s: not s.get("moving") and s.get("key") == "704", "motion disabled mid-flight")
            self.assertAlmostEqual(snap["start"], snap["targetStart"], delta=0.5)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
