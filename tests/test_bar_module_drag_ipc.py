"""Exercise the bar editor through pointer/key events in the real, isolated shell."""
import json
import os
import shutil
import subprocess
import time
from pathlib import Path
import unittest

import test_bar_edges_ipc as display


PROBE = """
    property var boardMouse: null
    IpcHandler {
        target: "bardrag"
        function open(): bool {
            controlCenter.openFrom(null, "bar")
            if (!rootShell.boardMouse)
                rootShell.boardMouse = Qt.createQmlObject("import QtTest; TestEvent {}", controlCenter.contentItem)
            return !!rootShell.boardMouse
        }
        function frame(): string {
            const p = controlCenter.activePage, b = p?.qaBoard
            if (!b || !controlCenter.visible || !b.width) return "{}"
            return JSON.stringify({order: BarConfig.moduleOrder, hidden: BarConfig.hiddenModules,
                dragged:b.dragged, armed:b.armed, section:b.targetLane?.section || "", slot:b.targetSlot, selected:b.selected,
                markerIndex:b.targetMarkerIndex, markerAfter:b.targetMarkerAfter,
                ids:b.lanes.map(l=>l.ids), cols:b.lanes.map(l=>l.columns), writes:BarConfig.qaSaves, scroll:p.contentY,
                compact:BarConfig.compact, compactTop:p.mapFromItem(p.qaCompact,0,0).y,
                compactBottom:p.mapFromItem(p.qaCompact,0,0).y+p.qaCompact.height, boardTop:p.mapFromItem(b,0,0).y,
                viewportHeight:p.height,
                searchFocus:controlCenter.searchFocused, bounds:b.lanes.every(l=>l.width <= p.width+1 && Array.from({length:l.count},
                    (_,i)=>l.itemAt(i)).every(c=>c.x>=0 && c.x+c.width <= l.width+1)),
                language:I18n.language, scale:FontConfig.scale, edge:BarConfig.effectivePosition})
        }
        function reveal(section: string): void {
            const p = controlCenter.activePage, b=p.qaBoard, lane = b.lanes.find(l=>l.section === section)
            const item = lane || b
            p.cancelFlick()
            p.contentY = Math.max(0, Math.min(p.contentHeight-p.height,
                p.contentItem.mapFromItem(item,0,0).y - (lane ? 40 : 0)))
        }
        function scrollTop(): void {
            const p=controlCenter.activePage
            p.cancelFlick(); p.contentY=0
        }
        function wheelBody(name: string, amount: int): bool {
            const p=controlCenter.activePage, b=p?.qaBoard
            const lane=b?.lanes.find(l=>l.ids.includes(name))
            const item=lane?.itemAt(lane.ids.indexOf(name))
            if (!item) return false
            const pos=p.mapFromItem(item,item.width*0.75,item.height/2)
            if (pos.x<0 || pos.x>=p.width || pos.y<0 || pos.y>=p.height) return false
            rootShell.boardMouse.mouseWheel(p,pos.x,pos.y,0,Qt.NoModifier,0,amount,0)
            return true
        }
        function adjustClip(px: real): bool {
            const p=controlCenter.activePage, old=p.height
            p.anchors.bottomMargin=px
            return Math.abs(old-p.height)>0.01
        }
        function pointer(action: string, name: string, part: string): bool {
            const p=controlCenter.activePage, b=p?.qaBoard, mouse=rootShell.boardMouse
            if (!b || !mouse) return false
            let pos
            if (name === "outside") pos = Qt.point(2, 2)
            else if (name === "edge") pos = Qt.point(p.width/2,p.height-3)
            else if (name === "compact") pos = p.mapFromItem(p.qaCompact,p.qaCompact.width/2,p.qaCompact.height/2)
            else {
                const lane=b.lanes.find(l=>l.section === name || l.ids.includes(name))
                if (!lane) return false
                const item=lane.section === name ? lane : lane.itemAt(lane.ids.indexOf(name))
                let x = part === "after" ? item.width-4 : part === "grip" ? item.gripArea.width/2
                      : part === "select" ? item.width/2 : part === "body" ? item.width*.75 : 4
                pos=p.mapFromItem(item,x,part === "header" ? 4 : item.height/2)
            }
            if(pos.x<0 || pos.x>=p.width || pos.y<0 || pos.y>=p.height) return false
            if(action==="press") return mouse.mousePress(p,pos.x,pos.y,Qt.LeftButton,Qt.NoModifier,0)
            if(action==="move") return mouse.mouseMove(p,pos.x,pos.y,0,Qt.LeftButton,Qt.NoModifier)
            return mouse.mouseRelease(p,pos.x,pos.y,Qt.LeftButton,Qt.NoModifier,0)
        }
        function searchKey(): bool { return rootShell.boardMouse.keyClick(Qt.Key_F,Qt.ControlModifier,0) && controlCenter.searchFocused }
        function cancelKey(): bool { return rootShell.boardMouse.keyClick(Qt.Key_Escape,Qt.NoModifier,0) }
        function focus(name: string): bool {
            const p=controlCenter.activePage, nav=p.gridNavigation
            for(let i=0;i<nav.count;i++){
                const it=nav.itemAt(i)
                if(it?.objectName === "barModule-"+name || it?.modelData?.key === name
                        || name === "compact" && it?.objectName === "bar-compact-stats"){
                    controlCenter.navZone="content"; controlCenter.contentFocusIndex=i; return true
                }
            }
            return false
        }
        function enter(): bool { return rootShell.boardMouse.keyClick(Qt.Key_Return,Qt.NoModifier,0) }
        function variant(edge:string, style:string, language:string, scale:real): void {
            BarConfig.setPosition(edge); Theme.uiStyle=style; I18n.language=language; FontConfig.savedScale=scale
        }
        function invalid(): bool {
            return !BarConfig.moveModuleAt("missing","left",0)
                && !BarConfig.moveModuleAt("clock","missing",0)
                && !BarConfig.moveModuleAt("clock","center",-1)
                && !BarConfig.moveModuleAt("clock","center",0.5)
                && !BarConfig.moveModuleAt("clock","center",99)
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires a disposable compositor")
class BarModuleDragTests(unittest.TestCase):
    def setUp(self):
        self.f = display.BarEdgesTests()
        self.f.setUp()
        self.addCleanup(self.f.doCleanups)
        shell = Path(self.f.shell)
        display.inject(shell, "    id: rootShell\n", PROBE)
        display.inject(shell.parent / "controlcenter/CCBarPage.qml", "    id: pageBar\n",
                       "    property alias qaBoard: modulesBoard\n    property alias qaCompact: compactSwitch\n")
        cfg = shell.parent / "BarConfig.qml"
        display.inject(cfg, "    id: root\n", "    property int qaSaves: 0\n")
        display.inject(cfg, "    function save() {\n", "        root.qaSaves++\n")

    def c(self, *args):
        return self.f.call(*args, target="bardrag")

    def frame(self):
        return json.loads(self.c("frame"))

    def wait(self, pred, name):
        return display.until(self.frame, lambda d: bool(d) and pred(d), name)

    def point(self, op, module, part):
        self.assertEqual(self.c("pointer", op,module,part),"true",(op,module,part,self.frame()))

    def drag(self, module, target, side):
        self.point("press",module,"body")
        self.point("move",target,side)
        s=self.frame()
        self.assertEqual(s["dragged"],module,s)
        self.point("release",target,side)
        return self.frame()

    def test_drag_cancel_persist_and_keyboard(self):
        with self.f.shell_session():
            self.assertEqual(self.c("open"),"true")
            self.wait(lambda d: d["bounds"],"presented editor")
            self.c("reveal","left")
            base=self.frame()
            self.assertEqual(self.c("invalid"),"true")
            self.point("press","workspaces","body")
            # The panel animates viewport height during initial layout and scaling.
            # Even fractional clip changes must not cancel an armed or active grab.
            self.assertEqual(self.c("adjustClip","0.5"),"true")
            self.point("move","mpris","after")
            self.assertEqual(self.c("adjustClip","0"),"true")
            held=self.frame()
            self.assertEqual((held["dragged"],held["section"],held["slot"]),("workspaces","left",3))
            self.assertEqual(held["order"],base["order"])
            self.assertEqual(held["writes"],base["writes"])
            self.assertEqual(self.c("cancelKey"),"true")
            self.point("release","mpris","after")
            self.assertEqual(self.frame()["writes"],base["writes"])
            self.assertEqual(self.frame()["dragged"],"")
            # A user can leave the sidebar search focused before picking a block.
            self.assertEqual(self.c("searchKey"),"true")
            self.point("press","workspaces","grip")
            self.point("move","mpris","after")
            self.assertEqual(self.c("cancelKey"),"true")
            self.point("release","mpris","after")
            self.assertEqual(self.frame()["writes"],base["writes"])
            self.assertTrue(self.frame()["searchFocus"])
            self.assertEqual(self.c("cancelKey"),"true")  # normal Escape leaves the empty search
            self.assertFalse(self.frame()["searchFocus"])
            self.point("press","workspaces","body")
            self.point("move","outside","")
            self.point("release","outside","")
            self.assertEqual(self.frame()["writes"],base["writes"])
            self.drag("workspaces","window","before")  # adjacent gap is already its place
            self.assertEqual(self.frame()["writes"],base["writes"])
            moved=self.drag("workspaces","mpris","after")
            self.assertEqual(moved["order"]["left"],["window","mpris","workspaces"])
            self.assertEqual(moved["writes"],base["writes"]+1)
            back=self.drag("workspaces","window","before")
            self.assertEqual(back["order"]["left"],base["order"]["left"])
            # Pull the only center item to the visual far end of horizontal right.
            self.c("reveal","center")
            self.assertEqual(self.frame()["ids"][2],list(reversed(base["order"]["right"])))
            moved=self.drag("clock","volume","after")
            self.assertEqual(moved["order"]["right"][0],"clock")
            self.assertEqual(moved["order"]["center"],[])
            self.assertEqual(moved["writes"],base["writes"]+3)
            self.c("reveal","center")
            moved=self.drag("clock","center","header")
            self.assertEqual(moved["order"],base["order"])
            self.assertEqual(moved["writes"],base["writes"]+4)
            self.assertEqual(self.c("focus","mpris"),"true")
            self.assertEqual(self.c("enter"),"true")
            self.assertEqual(self.frame()["selected"],"mpris")
            self.assertEqual(self.c("focus","visibility"),"true")
            self.assertEqual(self.c("enter"),"true")
            self.assertIn("mpris",self.frame()["hidden"])
            self.assertEqual(self.c("focus","prev"),"true")
            self.assertEqual(self.c("enter"),"true")
            self.assertEqual(self.frame()["order"]["left"][1],"mpris")
            for destination in ("center", "left"):
                self.assertEqual(self.c("focus",destination),"true")
                self.assertEqual(self.c("enter"),"true")
                self.assertEqual(self.frame()["order"][destination][-1],"mpris")
            self.c("reveal","left")
            moved=self.drag("mpris","clock","before")
            self.assertEqual(moved["order"]["center"],["mpris","clock"])
            self.assertIn("mpris",moved["hidden"])
            display.until(lambda: json.loads(self.f.config.read_text()),lambda d: d["moduleOrder"]==moved["order"]
                          and "mpris" in d["hiddenModules"],"persisted after release")
            self.assertNotRegex(self.f.log.read_text(),r"TypeError|ReferenceError|Cannot assign|Binding loop")
        with self.f.shell_session():
            self.c("open")
            self.wait(lambda d: d["order"]["center"]==["mpris","clock"] and "mpris" in d["hidden"],"restored")

    def test_styles_sizes_language_edges_and_viewport_scroll(self):
        with self.f.shell_session():
            self.c("open")
            self.wait(lambda d:d["bounds"],"layout ready")
            for edge in ("top","bottom","left","right"):
                for style in ("glass","material","classic"):
                    for lang in ("ru","en"):
                        for scale in ("1.0","1.5"):
                            self.c("variant",edge,style,lang,scale)
                            s=self.wait(lambda d:d["bounds"] and d["edge"]==edge and d["scale"]==float(scale)
                                        and d["language"]==lang,"editor geometry")
                            expected=s["order"]["right"]
                            self.assertEqual(s["ids"][2],expected[::-1] if edge in ("top","bottom") else expected)
            # A vertical bar's bottom group reads top-to-bottom, unlike the mirrored
            # horizontal end group. Exercise the pointer conversion, not just its labels.
            self.c("reveal","right")
            original=self.frame()["order"]["right"]
            moved=self.drag(original[0],original[1],"after")
            self.assertEqual(moved["order"]["right"][:2],list(reversed(original[:2])))
            self.c("reveal","left")
            self.point("press","workspaces","body")
            self.point("move","edge","")
            s=self.frame()
            self.wait(lambda d:d["scroll"]>s["scroll"],"autoscroll during drag")
            self.point("release","outside","")

    def test_whole_card_selection_row_boundary_and_compact_switch(self):
        frames=os.getenv("FENESTRA_BAR_DRAG_FRAMES")
        if frames:
            Path(frames).mkdir(parents=True,exist_ok=True)
        with self.f.shell_session():
            self.assertEqual(self.c("open"),"true")
            self.wait(lambda d:d["bounds"],"presented editor")
            self.c("scrollTop")
            start=self.wait(lambda d:d["compactTop"]>=0 and d["compactBottom"]<d["viewportHeight"]
                            and d["compactBottom"]<d["boardTop"],"compact switch visible near top")
            self.point("press","compact","")
            self.point("release","compact","")
            altered=self.wait(lambda d:d["compact"]!=start["compact"],"compact toggled by mouse")
            self.assertEqual(altered["writes"],start["writes"]+1)
            self.assertEqual(self.c("focus","compact"),"true")
            self.assertEqual(self.c("enter"),"true")
            self.wait(lambda d:d["compact"]==start["compact"],"keyboard toggles compact settings")
            if frames and shutil.which("grim"):
                time.sleep(.15)
                subprocess.run(["grim",str(Path(frames)/"compact-switch.png")],env=self.f.env,check=True,timeout=6)

            self.c("reveal","left")
            base=self.frame()
            self.point("press","mpris","body")
            self.assertEqual(self.frame()["armed"],"mpris")
            self.point("release","mpris","body")
            selected=self.frame()
            self.assertEqual(selected["selected"],"mpris")
            self.assertEqual(selected["dragged"],"")
            self.assertEqual(selected["writes"],base["writes"])
            self.assertEqual(selected["order"],base["order"])
            self.assertEqual(self.c("wheelBody","window","-120"),"true")
            self.wait(lambda d:d["scroll"]>selected["scroll"],"wheel over tile scrolls page")

            self.c("reveal","right")
            original=self.frame()
            cols=original["cols"][2]
            ids=original["ids"][2]
            self.assertGreater(len(ids),cols,"right lane should wrap on fixture viewport")
            # Point after the last tile of one row. The visual preview stays
            # beside that tile, even though its slot is the start of the next row.
            source=ids[1] if cols==1 else ids[0]
            self.point("press",source,"body")
            self.point("move",ids[cols-1],"after")
            held=self.wait(lambda d:d["dragged"]==source and d["slot"]==cols,"row-end insertion")
            self.assertEqual(held["markerIndex"],cols-1)
            self.assertTrue(held["markerAfter"])
            self.assertEqual(held["writes"],original["writes"])
            self.assertEqual(held["order"],original["order"])
            if frames and shutil.which("grim"):
                time.sleep(.15)
                subprocess.run(["grim",str(Path(frames)/"row-insertion.png")],env=self.f.env,check=True,timeout=6)
            self.assertEqual(self.c("cancelKey"),"true")
            self.point("release",ids[cols-1],"after")
            self.assertEqual(self.frame()["writes"],original["writes"])
            # The next row is precisely the same insertion slot, but the
            # marker should be on the leading edge of its own first card.
            self.point("press",source,"body")
            self.point("move",ids[cols],"before")
            held=self.wait(lambda d:d["dragged"]==source and d["slot"]==cols,"next-row insertion")
            self.assertEqual(held["markerIndex"],cols)
            self.assertFalse(held["markerAfter"])
            self.assertEqual(self.c("cancelKey"),"true")
            self.point("release",ids[cols],"before")
            self.assertEqual(self.frame()["order"],original["order"])


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
