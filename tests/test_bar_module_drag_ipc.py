"""Exercise the bar editor through pointer/key events in the real, isolated shell."""
import json
import os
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
                dragged:b.dragged, section:b.targetLane?.section || "", slot:b.targetSlot, selected:b.selected,
                ids:b.lanes.map(l=>l.ids), writes:BarConfig.qaSaves, scroll:p.contentY,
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
            else {
                const lane=b.lanes.find(l=>l.section === name || l.ids.includes(name))
                if (!lane) return false
                const item=lane.section === name ? lane : lane.itemAt(lane.ids.indexOf(name))
                let x = part === "after" ? item.width-4 : part === "grip" ? item.gripArea.width/2
                      : part === "select" ? item.width/2 : 4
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
                if(it?.objectName === "barModule-"+name || it?.modelData?.key === name){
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
                       "    property alias qaBoard: modulesBoard\n")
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
        self.point("press",module,"grip")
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
            self.point("press","workspaces","grip")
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
            # A user can leave the sidebar search focused before picking a grip.
            self.assertEqual(self.c("searchKey"),"true")
            self.point("press","workspaces","grip")
            self.point("move","mpris","after")
            self.assertEqual(self.c("cancelKey"),"true")
            self.point("release","mpris","after")
            self.assertEqual(self.frame()["writes"],base["writes"])
            self.assertTrue(self.frame()["searchFocus"])
            self.assertEqual(self.c("cancelKey"),"true")  # normal Escape leaves the empty search
            self.assertFalse(self.frame()["searchFocus"])
            self.point("press","workspaces","grip")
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
            self.point("press","workspaces","grip")
            self.point("move","edge","")
            s=self.frame()
            self.wait(lambda d:d["scroll"]>s["scroll"],"autoscroll during drag")
            self.point("release","outside","")
