"""Measure the user-configured side bar on the actual layer surface."""
import itertools
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display

HOOK = """
    IpcHandler {
        target: "testsidegroups"
        function configure(edge: string, style: string, family: string, scale: real): void {
            Theme.sheenEnabled = false
            Theme.uiStyle = family
            BarConfig.style = style
            FontConfig.savedScale = scale
            BarConfig.setPosition(edge)
        }
        function workspaces(count: int): void {
            const output = mainPanel.screen?.name ?? ""
            NiriService.handleNiriEvent({WorkspacesChanged:{workspaces: Array.from({length:count}, (_,i) =>
                ({id:i+1,idx:i+1,output:output,is_active:i===0}))}})
        }
        function edit(): void {
            BarConfig.moveModuleToSection("power", "left")
            BarConfig.moveModule("power", -1)
            BarConfig.moveModule("layout", 1)
        }
        function loneClock(on: bool): void {
            BarConfig.hiddenModules = on ? Object.keys(BarConfig.moduleMeta).filter(id=>id!=="clock") : []
        }
        function scroll(toEnd: bool): void {
            const f=sideRailLoader.item.children.find(c => c.contentY !== undefined)
            f.contentY = toEnd ? f.contentHeight-f.height : 0
        }
        function view(): string {
            const rail=sideRailLoader.item
            if (!rail) return "{}"
            const f=rail.children.find(c => c.contentY !== undefined), modules={}
            for (const id of Object.keys(BarConfig.moduleMeta)) {
                const tile=rail.itemFor(id)
                if (tile?.visible && tile.height > 0) {
                    const p=tile.mapToItem(f.contentItem,0,0)
                    modules[id]=[p.x,p.y,tile.width,tile.height]
                }
            }
            return JSON.stringify({style:BarConfig.style,theme:Theme.renderStyle,edge:BarConfig.effectivePosition,
                scale:FontConfig.scale,modules:modules,viewport:[f.width,f.height],content:f.contentHeight,
                scroll:f.contentY,order:BarConfig.moduleOrder,gap:rail.groupGap})
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class SideGroupTests(unittest.TestCase):
    def test_sections_match_editor_center_and_are_reachable(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        shell.use_fixture_stream()
        display.inject(Path(shell.shell), "    id: rootShell\n", HOOK)
        def call(*args):
            return shell.call(*args, target="testsidegroups")
        def state():
            return json.loads(call("view"))

        def check(data):
            mods = data["modules"]
            order = data["order"]
            if "clock" not in mods or "workspaces" not in mods:
                return False
            # This includes the editor's bottom group: first settings row is the
            # first painted row. No port of the horizontal right-to-left anchors.
            expected = [k for sec in ("left","center","right") for k in order[sec] if k in mods]
            actual = sorted(mods, key=lambda k: mods[k][1])
            self.assertEqual(expected, actual)
            boxes = [mods[k] for k in actual]
            self.assertTrue(all(b[1] >= a[1]+a[3]-1 for a,b in zip(boxes,boxes[1:])), boxes)
            vw, vh = data["viewport"]
            self.assertTrue(all(display.within(box, [0,0,vw,data["content"]]) for box in boxes), boxes)
            h = mods["clock"][3]
            # The middle group stays at the viewport midpoint if it has room;
            # otherwise it moves only as much as the nearest neighbour demands.
            before = [mods[k] for k in order["left"] if k in mods]
            after = [mods[k] for k in order["right"] if k in mods]
            lo = max((x[1]+x[3]+data["gap"] for x in before), default=0)
            hi = min((x[1]-data["gap"]-h for x in after), default=data["content"]-h)
            self.assertAlmostEqual(mods["clock"][1], max(lo,min(hi,(data["content"]-h)/2)),delta=1)
            return True

        with shell.shell_session():
            call("workspaces","3")
            for edge,style,family,scale in itertools.product(("left","right"),("islands","dynamic","monolithic","full"),
                                                            ("material","glass","classic"),(1,1.5)):
                with self.subTest(edge=edge,style=style,theme=family,scale=scale):
                    call("configure",edge,style,family,str(scale))
                    def settled():
                        data=state()
                        if (data.get("edge"),data.get("style"),data.get("theme"),data.get("scale"))!=(edge,style,family,scale):
                            return False
                        try:
                            return check(data)
                        except AssertionError as mismatch:
                            self.mismatch=mismatch;return False
                    try:
                        display.until(settled,bool,"presented and registered groups",timeout=3)
                    except AssertionError:
                        if getattr(self,"mismatch",None):
                            raise self.mismatch
                        raise
                    self.mismatch=None

            call("edit")
            display.until(state,lambda d: (d["order"]["left"] == ["workspaces","window","power","mpris"]
                                          and d["order"]["right"][3]=="network"),"editor reorder")
            self.assertTrue(check(state()))

            call("configure","right","dynamic","material","1")
            call("loneClock","true")
            single=display.until(state,lambda s: set(s.get("modules",{}))=={"clock"},"center only")
            self.assertAlmostEqual(single["viewport"][1],single["modules"]["clock"][3],delta=1,
                                   msg="empty sections may not allocate gaps")
            call("loneClock","false")
            call("workspaces","80")
            display.until(state,lambda s:s["content"]>s["viewport"][1]+100,"real overflow")
            call("scroll","true")
            end=display.until(state,lambda s:s["scroll"]>0 and abs(s["scroll"]-(s["content"]-s["viewport"][1]))<1,"end of rail")
            lowest=max(end["modules"].values(),key=lambda box:box[1])
            self.assertLessEqual(lowest[1]+lowest[3]-end["scroll"],end["viewport"][1]+1)
            self.assertGreaterEqual(lowest[1]-end["scroll"],-1)
            call("scroll","false")
            first=display.until(state,lambda s:s["scroll"]==0,"start of rail")
            self.assertAlmostEqual(first["modules"]["workspaces"][1],0,delta=1)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
