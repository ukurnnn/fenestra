"""Actual status-bar button, popup and compositor. No login session or real devices."""
import itertools
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import time
import unittest

import test_bar_edges_ipc as display

STATS = """pragma Singleton
import QtQuick
Item {
    property int sampleCount: 90
    readonly property int historyLimit: 60
    property real cpuUsage: 24
    property real ramUsage: 55
    property int ramUsedMb: 9000
    property int ramTotalMb: 16384
    property real cpuTemp: 46
    readonly property bool tempAvailable: cpuTemp >= 0
    property var cpuHistory: [19,18,17,20,19,21,24,22,18,17,19,22,25,24,30,34,32,28,31,42,61,72,65,56,48,53,46,34,29,25,24,20,17,19,23,26,32,43,47,51,48,42,37,29,24,25,28,31,26,22,21,21,23,26,29,28,24,22,23,24]
    property var ramHistory: Array.from({length:60}, (_,i) => 50 + Math.min(5,Math.floor(i/7)))
    property var tempHistory: Array.from({length:60}, (_,i) => Math.round(44 + 4*Math.sin(i/13) + i/12))
}
"""

HOOK = """
    property var qaEvent: null
    function qaBtn() { return BarConfig.vertical ? sideRailLoader.item?.itemFor("sysmon") : sysIsland }
    function qaCard() { return sysPopup.item?.contentItem.children.find(c => c instanceof BarPopupSurface) }
    IpcHandler {
        target: "monitorqa"
        function configure(style:string, light:bool, scale:real, edge:string): void {
            Theme.sheenEnabled = false
            const palette = light ? Object.assign({}, Theme.fallbackColors, {bg:"#f4f3fa", surface:"#ebe9f2", surface1:"#dedce7",
                fg:"#191b25", fgMuted:"#494b59", accent:"#345f93", accent2:"#594e90", orange:"#874621"}) : Theme.fallbackColors
            Theme.studioDraft = {style:style, preset:{palette:palette}}
            FontConfig.setScale(scale); I18n.select(scale > 1 ? "ru" : "en")
            BarConfig.compact = true; BarConfig.setPosition(edge)
        }
        function input(): bool {
            try { rootShell.qaEvent = Qt.createQmlObject("import QtTest; TestEvent {}", rootShell) } catch (e) {}
            return !!rootShell.qaEvent
        }
        function clickBar(): bool {
            const b=rootShell.qaBtn()
            if (!b || !b.visible || b.width<1 || b.height<1) return false
            const p=b.mapToItem(mainPanel.contentItem,b.width/2,b.height/2)
            return rootShell.qaEvent.mouseClick(mainPanel.contentItem,p.x,p.y,Qt.LeftButton,Qt.NoModifier,0)
        }
        function close(): void { sysPopup.item?.dismiss() }
        function loaded(): bool { return !!sysPopup.item }
        function fresh(): void {
            SystemStats.sampleCount=1; SystemStats.cpuHistory=[0]; SystemStats.cpuUsage=0
            SystemStats.ramHistory=[]; SystemStats.ramUsedMb=0; SystemStats.ramTotalMb=0
            SystemStats.tempHistory=[]; SystemStats.cpuTemp=-1
        }
        function spike(): void {
            SystemStats.sampleCount=3; SystemStats.cpuHistory=[0,0,100]; SystemStats.cpuUsage=100
            SystemStats.ramUsage=100; SystemStats.ramUsedMb=32768; SystemStats.ramTotalMb=32768; SystemStats.ramHistory=[100]
            SystemStats.cpuTemp=116; SystemStats.tempHistory=[110,116]
        }
        function compact(): void { const card=rootShell.qaCard(); card.preferredWidth=205; card.preferredHeight=220 }
        function state(): string {
            const win=sysPopup.item, card=rootShell.qaCard()
            if (!win?.visible || !card) return "{}"
            const texts=[], plots=[], buttons=[], contrast=[]
            function ratio(a,b) { const x=Theme.luminance(a)+.05,y=Theme.luminance(b)+.05; return Math.max(x,y)/Math.min(x,y) }
            if (win.ink !== undefined) contrast.push(ratio(win.ink,Theme.bg),ratio(win.subInk,Theme.bg))
            let scroll=null
            function walk(i) {
                if (!i.visible) return
                if (typeof i.text==="string" && typeof i.paintedWidth==="number" && i.text)
                    texts.push([i.text,i.width,i.paintedWidth])
                if (i.foreground !== undefined && i.secondary !== undefined && i.line !== undefined)
                    contrast.push(ratio(i.foreground,i.color),ratio(i.secondary,i.color),ratio(i.line,i.color))
                if (typeof i.slots==="number" && typeof i.ceiling==="number")
                    plots.push([i.slots,i.samples.length,i.ceiling,i.active])
                if (i instanceof Flickable) scroll=[i.contentY,i.contentHeight,i.height]
                if (i.Accessible?.role === Accessible.Button) buttons.push(i.Accessible.name)
                for (const child of i.children??[]) walk(child)
            }
            walk(card)
            return JSON.stringify({rect:[card.x,card.y,card.width,card.height], output:[win.width,win.height],texts,
                plots,buttons,scroll,contrast,raw:[SystemStats.cpuUsage,SystemStats.ramUsage,SystemStats.ramTotalMb],edge:win.barEdge,light:Theme.materialLight,style:Theme.renderStyle,scale:FontConfig.scale})
        }
    }
"""

def prepare(f, synthetic=True):
    files = Path(f.shell).parent
    if synthetic:
        (files / "SystemStats.qml").write_text(STATS)
    display.inject(Path(f.shell), "    id: rootShell\n", HOOK)
    (files / "widget-config.json").write_text(json.dumps({**json.loads((files / "widget-config.default.json").read_text()),
                                                           "clocksEnabled":False,"statsEnabled":False}))
    (files / "dock-config.json").write_text(json.dumps({**json.loads((files / "dock-config.default.json").read_text()),
                                                         "enabled":False}))

def capture(f, state, stem, directory):
    if not directory: return
    out=Path(directory); out.mkdir(parents=True, exist_ok=True)
    time.sleep(.14)
    x,y,w,h=state["rect"]
    geom=f"{math.floor(x)},{math.floor(y)} {math.ceil(x+w)-math.floor(x)}x{math.ceil(y+h)-math.floor(y)}"
    subprocess.run(["grim", "-g", geom, str(out / (stem + ".png"))], env=f.env, check=True, timeout=6)
    if stem in ("before","after"):
        subprocess.run(["grim", str(out / (stem + "-full.png"))], env=f.env, check=True, timeout=6)

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland/qs")
class MonitorPopup(unittest.TestCase):
    def setUp(self):
        self.f=display.BarEdgesTests()
        self.addCleanup(self.f.doCleanups); self.f.setUp()
        # Opt into the real Niri adapter only for a socket inside this verified
        # disposable runtime. Even an inherited NIRI_SOCKET cannot reach login.
        runtime = Path(self.f.env["XDG_RUNTIME_DIR"]).resolve()
        socket = Path(self.f.env.get("NIRI_SOCKET", "/no-private-niri")).resolve()
        if not (os.getenv("FENESTRA_MONITOR_NATIVE_NIRI") == "1"
                and socket.parent == runtime and socket.is_socket()):
            self.f.use_fixture_stream()
    def qa(self, *args):
        return self.f.call(*map(str,args), target="monitorqa")
    def state(self):
        return json.loads(self.qa("state"))
    def test_resource_popup(self):
        prepare(self.f)
        output=os.environ.get("FENESTRA_MONITOR_FRAMES")
        with self.f.shell_session():
            if self.qa("input") != "true": self.skipTest("requires QtTest input")
            for style,light,zoom,edge in itertools.product(("material","glass","classic"),(False,True),(1,1.5),display.EDGES):
                with self.subTest(style=style, light=light, zoom=zoom, edge=edge):
                    self.qa("configure",style,str(light).lower(),zoom,edge)
                    display.until(self.f.state,lambda s:s["edge"]==edge and s["scale"]==zoom and s["rail"]==(edge in ("left","right")),edge)
                    self.assertEqual(self.qa("clickBar"),"true")
                    s=display.until(self.state,lambda s:s.get("edge")==edge and s.get("style")==style and s.get("light")==light,"mapped system monitor")
                    self.assertTrue(display.within(s["rect"],[0,0,*s["output"]]))
                    self.assertEqual(len(s["contrast"]),5)
                    self.assertGreaterEqual(min(s["contrast"]),4.5)
                    labels=[r[0] for r in s["texts"]]
                    for label in ("24 %","55 %","46 °C",("8.8 of 16.0 GiB" if zoom==1 else "8,8 из 16,0 ГиБ")):
                        self.assertIn(label,labels)
                    self.assertEqual(s["plots"],[[60,60,100,True],[60,60,100,True],[60,60,150,True]])
                    for text,available,painted in s["texts"]:
                        self.assertLessEqual(painted,available+1.5,(text,available,painted))
                    if edge=="top" and zoom==1 and not light and style=="material": capture(self.f,s,"after",output)
                    if edge=="left" and zoom==1.5 and light and style=="glass": capture(self.f,s,"glass-light-ru-150-left",output)
                    if edge=="bottom" and zoom==1 and not light and style=="classic": capture(self.f,s,"classic-dark-bottom",output)
                    self.qa("close"); display.until(self.state,lambda s:not s,"unmap")
            self.qa("configure","material","false",1,"top")
            display.until(self.f.state,lambda s:s["edge"]=="top" and not s["rail"],"bar at top")
            self.qa("fresh"); self.qa("clickBar")
            s=display.until(self.state,lambda s:bool(s.get("texts")),"missing sensors")
            labels=[r[0] for r in s["texts"]]; self.assertEqual(labels.count("—"),3)
            self.assertIn("No sensor reading",labels); self.assertIn("Memory data unavailable",labels)
            self.assertEqual(s["plots"],[[60,0,100,True]])
            capture(self.f,s,"no-sensor",output)
            self.qa("spike"); s=display.until(self.state,lambda s:"116 °C" in [r[0] for r in s["texts"]],"live readings")
            self.assertEqual(s["plots"],[[60,2,100,True],[60,1,100,True],[60,2,150,True]])
            self.qa("configure","material","true",1.5,"top"); self.qa("compact")
            s=display.until(self.state,lambda s:s["scale"]==1.5 and s["scroll"][1]>s["scroll"][2],"constrained 150% layout")
            for text,width,painted in s["texts"]: self.assertLessEqual(painted,width+1.5,text)
            keyboard=shutil.which("wtype")
            if keyboard:
                seat=subprocess.Popen([keyboard,"-s","6000"],env=self.f.env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
                try:
                    def key(k): subprocess.run([keyboard,"-s","140","-k",k,"-s","80"],env=self.f.env,check=True,timeout=4)
                    # Tab reaches the close action; End scrolls the constrained card.
                    key("Tab"); key("End")
                    display.until(self.state,lambda s:s and s["scroll"][0]>0,"keyboard scroll")
                    key("Return"); display.until(self.state,lambda s:not s,"keyboard activation")
                finally:
                    seat.terminate(); seat.wait(timeout=3)
        self.assertNotRegex(self.f.log.read_text(),r"(SystemMonitorPopup|MonitorTrace)\.qml:\d+:.*(?:Error|Binding loop|Cannot assign|undefined)")

    def test_live_linux_sampler(self):
        prepare(self.f, synthetic=False)
        with self.f.shell_session():
            if self.qa("input") != "true": self.skipTest("requires QtTest input")
            self.qa("configure","material","false",1,"top")
            self.assertEqual(self.qa("clickBar"),"true")
            s = display.until(self.state, lambda r:r and r["plots"][0][1] > 1 and r["raw"][2] > 0, "real /proc CPU delta and RAM")
            labels=[r[0] for r in s["texts"]]
            for reading in s["raw"][:2]: self.assertIn(f"{math.floor(reading+.5)} %", labels)
            self.assertTrue(any(" GiB" in label for label in labels))
            self.qa("close")
            display.until(lambda:self.qa("loaded"),lambda state:state=="false","lazy monitor and charts released")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
