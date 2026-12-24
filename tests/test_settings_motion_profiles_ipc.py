"""Profile-aware shared controls through real Settings navigation on a private display."""
import itertools
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display

HOOK = """
    property var qaMotionInput: null
    property var qaMotionObserved: null
    property string qaMotionKind: ""
    property var qaMotionEvents: []
    // Keep signal observation connected until the next IPC turn. This also
    // distinguishes a dropped synthetic input from a stale model update.
    Connections {
        target: root.qaMotionObserved
        ignoreUnknownSignals: true
        function onClicked() {
            if (root.qaMotionKind==="tile")
                root.qaMotionEvents=root.qaMotionEvents.concat([root.qaMotionObserved.modelData.id])
        }
        function onToggled() {
            if (root.qaMotionKind==="switch")
                root.qaMotionEvents=root.qaMotionEvents.concat([root.qaMotionObserved.checked])
        }
        function onSelected(id) {
            if (root.qaMotionKind==="tab")
                root.qaMotionEvents=root.qaMotionEvents.concat([id])
        }
    }
    function observeMotion(item,kind) {
        qaMotionKind=kind
        qaMotionEvents=[]
        qaMotionObserved=item
    }
    function motionFind(item,predicate) {
        if (!item) return null
        if (predicate(item)) return item
        for (const child of item.children ?? []) {
            const found=motionFind(child,predicate)
            if (found) return found
        }
        return null
    }
    function motionGrid() { return activePage?.gridNavigation?.groups.find(g=>g?.objectName==="bar-style-grid") }
    function motionSwitch() { return motionFind(activePage,item=>item.objectName==="bar-compact-stats") }
    function motionTabs() { return motionFind(root.contentItem,item=>item instanceof CCSectionTabs) }
    function motionInput() {
        if (!qaMotionInput) qaMotionInput=Qt.createQmlObject("import QtTest; TestEvent {}",root.contentItem)
        return qaMotionInput
    }
    function motionKey(item) {
        const nav=activePage.gridNavigation
        for (let i=0;i<nav.count;i++) {
            if (nav.itemAt(i)!==item) continue
            root.navZone="content"; root.contentFocusIndex=i
            keyHandler.forceActiveFocus(Qt.TabFocusReason)
            return motionInput().keyClick(Qt.Key_Return,Qt.NoModifier,0)
        }
        return false
    }
    IpcHandler {
        target: "settingsmotionqa"
        function configure(style: string, profile: string, speed: real, scale: real): void {
            Theme.sheenEnabled=true
            Theme.uiStyle=style
            Theme.motionProfile=profile
            Theme.motionSpeed=speed
            FontConfig.setScale(scale)
        }
        function pressTile(index: int): bool {
            const tile=root.motionGrid().itemAt(index)
            root.observeMotion(tile,"tile")
            return root.motionKey(tile)
        }
        function pressSwitch(): bool {
            const toggle=root.motionSwitch()
            root.observeMotion(toggle,"switch")
            return root.motionKey(toggle)
        }
        function pressTab(index: int): bool {
            const tabs=root.motionTabs()
            root.observeMotion(tabs,"tab")
            return root.motionInput().mouseClick(tabs,index ? tabs.width-1 : 1,tabs.height/2,Qt.LeftButton,Qt.NoModifier,0)
        }
        function off(reduced: bool): void {
            // Interrupt an actual keyboard press and in-flight selection in
            // this event turn rather than waiting until its animation ends.
            root.motionKey(root.motionGrid().itemAt(1))
            if (reduced) Theme.motionProfile="reduced"
            else Theme.sheenEnabled=false
        }
        function status(): string {
            const page=root.activePage, grid=root.motionGrid(), toggle=root.motionSwitch(), tabs=root.motionTabs()
            if (root.currentPage!=="bar" || !page?.visible || !grid || !toggle || !tabs || grid.count<2) return "{}"
            const pill=root.motionFind(tabs,item=>item.objectName==="cc-section-pill")
            const thumb=toggle.indicator?.children.find(c=>c instanceof Rectangle)
            if (!pill || !thumb || grid.itemAt(0).width<=0 || tabs.width<=0) return "{}"
            const finite=(item)=>{
                for (const o of item.data ?? []) {
                    if ((o instanceof CCMotionValue || o instanceof CCMotionColor) && o.running) return false
                }
                for (const child of item.children ?? []) if (!finite(child)) return false
                return true
            }
            const tiles=[]
            for (let i=0;i<grid.count;i++) {
                const item=grid.itemAt(i)
                const effect=item.children.find(c=>c instanceof MaterialPress)
                tiles.push({motion:item.motion,pressure:item.pressure,scale:item.contentScale,down:item.down,
                    radius:item.shapeRadius,targetRadius:item.restingRadius,pressTime:item.pressTime,
                    wave:!!effect?.active,settled:finite(item),active:item.active,
                    bounds:item.width>0 && item.height>0,
                    fill:String(item.color),targetFill:String(Theme.tileFill(item.active,item.hovered))})
            }
            const thumbTarget=3+Math.max(0,Math.min(1,toggle.visualPosition))*Math.max(0,toggle.indicator.width-thumb.width-6)
            return JSON.stringify({
                style:Theme.renderStyle,profile:Theme.motionProfile,speed:Theme.motionSpeed,
                intensity:Theme.motionIntensity,enabled:Theme.motionEnabled,scale:FontConfig.scale,
                feedback:Theme.motionFeedback,press:Theme.materialMotion?Theme.materialFade:Math.round(Theme.motionFeedback/2),
                modelStyle:BarConfig.style,modelCompact:BarConfig.compact,events:root.qaMotionEvents,
                navZone:root.navZone,focusIndex:root.contentFocusIndex,keyFocus:keyHandler.activeFocus,
                tiles,toggle:{checked:toggle.checked,motion:toggle.motion,x:thumb.x,target:thumbTarget,
                    width:thumb.width,track:toggle.indicator.width,settled:finite(toggle)},
                tabs:{language:I18n.language,progress:pill.progress,active:tabs.activeIndex,
                      x:pill.x,width:pill.width,track:tabs.width,settled:finite(tabs)}
            })
        }
    }
"""

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class SettingsMotionProfiles(unittest.TestCase):
    def test_real_controls_retarget_and_snap(self):
        fixture=display.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        fixture.use_fixture_stream()
        shell=Path(fixture.shell).parent
        display.inject(shell/"ControlCenter.qml","    id: root\n",HOOK)
        def call(*args): return fixture.call(*args,target="settingsmotionqa")
        def state(): return json.loads(call("status"))
        def settled(s):
            tiles=s.get("tiles",[])
            return bool(tiles) and all(t["settled"] and not t["wave"] and not t["down"] and abs(t["pressure"])<.001
                and abs(t["radius"]-t["targetRadius"])<.01 and t["bounds"] and t["fill"]==t["targetFill"] for t in tiles) and s["toggle"]["settled"] and s["tabs"]["settled"] and abs(s["toggle"]["x"]-s["toggle"]["target"])<.05 and abs(s["tabs"]["progress"]-s["tabs"]["active"])<.001
        with fixture.shell_session():
            fixture.call("open","bar",target="controlcenter")
            display.until(lambda:fixture.call("pageReady","bar"),lambda s:s=="true","Settings → Bar")
            for style,profile,scale in itertools.product(("classic","material","glass"),("calm","standard","expressive","reduced"),(1,1.5)):
                name=f"{style}-{profile}-{scale}"
                speed=.5 if profile=="expressive" else 2 if profile=="calm" else 1
                call("configure",style,profile,str(speed),str(scale))
                s=display.until(state,lambda s:(s.get("style"),s.get("profile"),s.get("scale"))==(style,profile,scale) and settled(s),name+" ready")
                before=s["toggle"]["checked"]
                # A physical key press/release completes a Qt event-loop
                # turn before the next input. Do not send all synthetic events
                # inside one JS invocation, which can read bindings and move
                # focus before a previous event has been processed. Do not
                # wait for visual animation completion between presses.
                expected_styles=["islands","dynamic","islands","dynamic","islands"]
                for i,expected in enumerate(expected_styles):
                    self.assertEqual(call("pressTile",str(i%2)),"true",(name,"tile",i))
                    display.until(state,lambda v:v.get("events")==[expected] and v.get("modelStyle")==expected
                                  and len(v.get("tiles",[]))>i%2 and v["tiles"][i%2]["active"],
                                  f"{name}: tile press {i} → {expected}")
                expected_switch=[not before,before,not before,before,not before]
                for i,expected in enumerate(expected_switch):
                    self.assertEqual(call("pressSwitch"),"true",(name,"switch",i))
                    display.until(state,lambda v:v.get("events")==[expected] and v.get("modelCompact")==expected
                                  and v.get("toggle",{}).get("checked")==expected,
                                  f"{name}: switch press {i} → {expected}")
                expected_tabs=["ru","en","ru","en","ru"]
                for i,expected in enumerate(expected_tabs):
                    self.assertEqual(call("pressTab",str(i%2)),"true",(name,"language",i))
                    display.until(state,lambda v:v.get("events")==[expected] and v.get("tabs",{}).get("language")==expected,
                                  f"{name}: tab click {i} → {expected}")
                s=display.until(state,settled,name+" all controls settle")
                self.assertEqual(s["toggle"]["checked"],not before,name)
                self.assertEqual((s["modelStyle"],s["modelCompact"]),("islands",not before),name)
                def persisted():
                    try:
                        return json.loads(fixture.config.read_text())
                    except (OSError,ValueError):
                        return {}
                display.until(persisted,lambda c:c.get("style")=="islands" and c.get("compact")== (not before),
                              name+" final rapid action persisted")
                self.assertTrue(all(t["pressTime"]==s["press"] for t in s["tiles"]),name)
                self.assertTrue(all(t["motion"]==s["enabled"] for t in s["tiles"]),name)
                self.assertEqual(s["enabled"],profile!="reduced",name)
                self.assertGreaterEqual(s["tabs"]["x"],0,name)
                self.assertLessEqual(s["tabs"]["x"]+s["tabs"]["width"],s["tabs"]["track"]+.01,name)
                self.assertGreaterEqual(s["toggle"]["x"],0,name)
                self.assertLessEqual(s["toggle"]["x"]+s["toggle"]["width"],s["toggle"]["track"]+.01,name)
                if profile=="expressive":
                    # Start a new real key press, then turn off motion without
                    # waiting for animation-completed events.
                    for reduced in (True,False):
                        call("configure",style,profile,str(speed),str(scale))
                        call("off",str(reduced).lower())
                        s=state()
                        self.assertFalse(s["enabled"],(name,s))
                        self.assertTrue(settled(s),(name,"not snapped immediately",s))
        self.assertNotRegex(fixture.log.read_text(),r"(CCMotion|CCSectionTabs|CCTile|CCSwitch|MaterialWave|BarConfig).*?(TypeError|ReferenceError|Binding loop)")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
