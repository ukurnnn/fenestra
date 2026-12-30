"""Per-output UX on two private headless outputs. No host Wayland or session bus."""
import json
import os
from pathlib import Path
import socketserver
import subprocess
import threading
import time
import unittest
from unittest.mock import patch

import test_monitor_placement_ipc as display
from test_monitor_placement_ipc import A, B, inject, wait
from wayland_pointer import VirtualPointer


PROBE = """
    property int delivered: 0
    // An ordinary client behind the layers receives pointer events outside
    // the actual island, dock, bar cells, OSD and widget input shapes.
    PanelWindow {
        screen: rootShell.second
        visible: !!rootShell.second
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        color: "#202737"
        MouseArea { anchors.fill: parent; onClicked: rootShell.delivered++ }
    }
    readonly property var first: Quickshell.screens.find(o => o.name === "HEADLESS-1") ?? null
    readonly property var second: Quickshell.screens.find(o => o.name === "HEADLESS-2") ?? null
    function ccPoint(p) {
        // Wayland positions the settings window inside the exclusive zone.
        const cc = controlCenter, edge = MonitorLayouts.edge(cc.screen, "bar")
        return JSON.stringify([p.x + (edge === "left" ? cc.screen.width - cc.width : 0),
                               p.y + (edge === "top" ? cc.screen.height - cc.height : 0)])
    }
    IpcHandler {
        target: "multimonitor"
        function stream(): void {
            NiriService.handleNiriEvent({WorkspacesChanged: {workspaces:
                [{id:1,idx:1,is_active:true,is_focused:true,output:rootShell.first.name}]}})
        }
        function setup(): void {
            const a = rootShell.first, b = rootShell.second
            NiriService.allWorkspaces = [{id:1,idx:1,is_active:true,is_focused:true,output:a.name}]
            for (const part of ["bar", "dock", "clock", "stats"])
                MonitorLayouts.patch(a, part, {enabled:true})
            MonitorLayouts.copy(a, b)
            MonitorLayouts.patch(b,"bar",{position:"right", style:"islands"})
            MonitorLayouts.patch(b,"dock",{position:"left", iconSize:48})
            MonitorLayouts.patch(b,"island",{enabled:true, position:"bottom"})
            MonitorLayouts.patch(b,"stats",{orientation:"column", position:"bottom-left"})
        }
        function feedback(): void { osd.showOsd({kind:"volume",value:55}, rootShell.second) }
        function page(which:string): void { controlCenter.openFrom(rootShell.second, which) }
        function change(which:string): void {
            const page = controlCenter.activePage, output = controlCenter.layoutScreen
            if (which === "layoutstudio") {
                page.tab = "widgets"
                page.widget = "clock"
                page.edit({style:"minimal",position:"custom",x:0.31,y:0.44,scale:0.85})
                WidgetConfig.setGridSize(48,output)
            } else if (which === "bar") page.edit("style", "full")
            else if (which === "dock") {
                page.edit("iconSize", 32)
                DockConfig.togglePin("probe-app",output)
            } else if (which === "widgets") page.toggle("seconds")
        }
        function button(group: int, key: string): string {
            const grid = controlCenter.activePage.gridNavigation.groups[group]
            for (let i = 0; i < grid.count; i++) {
                const b = grid.itemAt(i)
                if (b.modelData.name !== key && b.modelData.id !== key) continue
                const p = b.mapToItem(controlCenter.contentItem, b.width / 2, b.height / 2)
                return rootShell.ccPoint(p)
            }
            return "[]"
        }
        function mapPoint(name:string, x:real, y:real): string {
            const map = controlCenter.activePage.qaMap
            const o = Quickshell.screens.find(s => s.name === name)
            const p = map.mapToItem(controlCenter.contentItem,
                map.offsetX + (o.x + x - map.area.x) * map.ratio,
                map.offsetY + (o.y + y - map.area.y) * map.ratio)
            return rootShell.ccPoint(p)
        }
        function replay(redo:bool): void { controlCenter.activePage.qaHistory.replay(redo) }
        function editHere(enabled:bool): void { WidgetConfig.setEditMode(enabled,rootShell.second) }
        function handoff(kind:string): void {
            if (kind === "launcher") rootShell.desktopFor(rootShell.second).launcherDock.launcherRequested()
            if (kind === "calendar") controlCenter.openAndClose(calendarPopup)
            if (kind === "network") networkPopup.openOn(rootShell.second)
            if (kind === "async") {
                networkPopup.disconnectDevice("fixture")
                networkPopup.dismiss()
                controlCenter.openFrom(rootShell.first, "general")
            }
        }
        function systemOn(name: string): void {
            sysPopup.toggleFromBar(Quickshell.screens.find(o => o.name === name))
        }
        function studioOn(name: string): void {
            controlCenter.openFrom(Quickshell.screens.find(o => o.name === name), "layoutstudio")
        }
        function changeRail(): void { MonitorLayouts.patch(rootShell.second, "bar", {position:"left"}) }
        function target(): void { MonitorLayouts.selectTarget(rootShell.second) }
        function simulateMisplacedBar(): string {
            const bar = rootShell.desktopFor(rootShell.second).panel
            bar.screen = rootShell.first
            return bar.screen?.name ?? ""
        }
        function state(): string {
            const windows = {}, values = {}, cc = controlCenter, sys = sysPopup.item
            for (const d of desktops.instances) {
                const o = d.output, p = d.panel
                const button = d.trigger("sysmon")
                const pos = button?.mapToItem(p.contentItem, button.width/2, button.height/2)
                const panels = {}
                for (const part of ["clock","stats","bar","island","dock"]) {
                    const r = d.panelBounds(part)
                    panels[part] = [r.x,r.y,r.width,r.height]
                }
                windows[o.name] = {id:MonitorLayouts.idFor(o),panelScreen:p.screen?.name ?? "",width:o.width,height:o.height,x:o.x,y:o.y,
                    scale:MonitorLayouts.scaleFor(o),panels, bar:p.visible, dock:d.launcherDock.visible,
                    edit:WidgetConfig.editOn(o), dragging:d.clockWidget.mapPlacement.dragging,
                    sys:pos ? [pos.x + (p.effectivePosition === "right" ? o.width-p.width : 0),pos.y] : []}
                const settings = {}
                for (const part of ["bar","dock","island","clock","stats","grid","extensions"])
                    settings[part] = MonitorLayouts.settings(o,part)
                values[o.name] = settings
            }
            const card = sys?.interactionItem
            return JSON.stringify({windows,values,focus:CompositorService.focusedScreen?.name,
                target:MonitorLayouts.target?.name, writable:MonitorLayouts.writable,
                clicks:rootShell.delivered, count:desktops.instances.length,
                services:[BarNetworkService,WeatherService,BarMediaService,CavaService].map(s => s.views.length),
                system:sys?.visible && !sys.closing ? sys.screen.name : "",
                card:card ? [card.x,card.y,card.width,card.height] : [],
                studio:cc.visible && cc.activePage ? [cc.screen.name,cc.layoutScreen.name,cc.currentPage,
                    cc.activePage.previewScreen?.name ?? ""] : [],
                osd:osd.showing ? osd.screen.name : "", launcher:appLauncher.opened ? appLauncher.screen.name : "",
                network:networkPopup.visible && !networkPopup.closing ? networkPopup.screen.name : "",
                calendar:calendarPopup.visible ? calendarPopup.screen.name : ""})
        }
    }
"""


@unittest.skipUnless(display.HAS_MONITOR_FIXTURE, "requires isolated layer-shell integration tools")
class MultiMonitorTest(unittest.TestCase):
    def setUp(self):
        f = self.fixture = display.MonitorPlacementTest()
        self.addCleanup(f.doCleanups)
        f.setUp()
        f.env.update(FENESTRA_NO_GREETER_DISPLAY_SYNC="1", FENESTRA_NO_GREETER_PALETTE_SYNC="1",
                     FENESTRA_NIRI_GLASS="0")
        f.run_sway("output HEADLESS-2 transform 90 position -720 -220")
        source = Path(f.shell)
        for file, mark in ((source, display.BAR_PIX), (source.with_name("Dock.qml"), display.DOCK_PIX)):
            file.write_text(file.read_text().replace(mark, ""))
        inject(source, "    id: rootShell\n", PROBE)
        inject(source.parent / "controlcenter/CCLayoutStudioPage.qml", "    id: studio\n",
               "    readonly property alias qaMap: desktop\n    readonly property alias qaHistory: history")
        self.layout = source.with_name("monitor-layouts.json")
        # Only the fixture's private socket may receive input.
        with patch.dict(os.environ, XDG_RUNTIME_DIR=f.env["XDG_RUNTIME_DIR"], WAYLAND_DISPLAY=f.env["WAYLAND_DISPLAY"]):
            self.pointer = VirtualPointer()
        self.addCleanup(self.pointer.close)

    def call(self, *args):
        return self.fixture.call(*args, target="multimonitor")

    def state(self):
        return json.loads(self.call("state") or "{}")

    def ready(self):
        wait(self.state, lambda s: s.get("writable"), "monitor file")
        self.call("setup")
        return wait(self.state, lambda s: s.get("count") == 2 and s["windows"][B]["sys"]
                    and s["windows"][B]["panels"]["island"][2] > 30
                    and s["windows"][B]["scale"] == 1.5 and s["windows"][B]["panels"]["bar"][0] > 600,
                    "both panels and portrait rail")

    def click(self, x, y):
        # The portrait display starts at the top-left of the global bounding box.
        self.pointer.click(round(x), round(y), 2120, 1280)

    def screenshot(self, name):
        out = os.getenv("FENESTRA_TEST_DIAGNOSTICS")
        if not out:
            return
        Path(out).mkdir(parents=True, exist_ok=True)
        time.sleep(.4)
        for output in (A, B):
            path = Path(out) / f"{name}-{output}.png"
            subprocess.run(["grim", "-s", "1", "-o", output, str(path)], env=self.fixture.env,
                           check=True, timeout=5)

    def test_portrait_first_open_and_isolated_inspectors(self):
        with self.fixture.shell_session():
            initial = self.ready()
            b = initial["windows"][B]
            self.assertEqual([b[k] for k in ("x", "y", "width", "height")], [-720, -220, 720, 1280])
            self.assertEqual(initial["services"], [2]*4)
            self.assertEqual(initial["focus"], A)
            time.sleep(.45)
            self.click(*self.state()["windows"][B]["sys"])
            s = wait(self.state, lambda s: s.get("system") == B and s["card"][2] > 100, "first System Monitor")
            self.assertEqual(s["focus"], A)
            x, y, w, h = s["card"]
            self.assertTrue(x >= 0 and y >= 0 and x+w <= b["panels"]["bar"][0] and y+h <= b["panels"]["island"][1])
            self.screenshot("monitor")
            x, y, w, h = self.state()["windows"][B]["panels"]["island"]
            self.click(x+w/2, y+h/2)
            s = wait(self.state, lambda s: s.get("studio") == [B, B, "layoutstudio", B]
                     and not s["system"], "first Layout Studio via the independent island")
            self.assertEqual(s["focus"], A)
            self.screenshot("studio")
            for page in ("layoutstudio", "bar", "dock", "widgets"):
                if page != "layoutstudio":
                    self.call("page", page)
                    wait(self.state, lambda s: s.get("studio", [])[:3] == [B, B, page], page)
                self.call("change", page)
                self.assertEqual(initial["values"][A], self.state()["values"][A], page)
            result = self.state()["values"][B]
            self.assertEqual(result["grid"]["size"], 48)
            self.assertEqual(result["bar"]["style"], "full")
            self.assertEqual(result["dock"]["iconSize"], 32)
            self.assertIn("probe-app.desktop", result["dock"]["pinnedApps"])
            self.assertEqual(result["clock"]["style"], "minimal")
            self.assertNotEqual(result["clock"]["showSeconds"], initial["values"][B]["clock"]["showSeconds"])
            self.fixture.close_settings()
            self.call("feedback")
            self.assertEqual(self.state()["osd"], B)
            self.assertNotRegex(self.fixture.shell_log.read_text(), r"ReferenceError|TypeError|Binding loop|Unable to assign")

    def pointer_event(self, opcode, *args):
        p = self.pointer
        p.send(opcode, int(time.monotonic() * 1000) & 0xFFFFFFFF, *args)
        p.send(4)
        p.lib.wl_display_roundtrip(p.display)
        time.sleep(.045)

    def drag(self, start, end):
        x, y = start
        self.pointer_event(1, round(x), round(y), 2120, 1280)
        self.pointer_event(2, 0x110, 1)
        for i in range(1, 7):
            self.pointer_event(1, round(x+(end[0]-x)*i/6), round(y+(end[1]-y)*i/6), 2120, 1280)
        self.pointer_event(2, 0x110, 0)

    def test_studio_cross_output_gestures(self):
        def point(name, x, y):
            return json.loads(self.call("mapPoint", name, str(x), str(y)))

        def center(s, name, part):
            x, y, w, h = s["windows"][name]["panels"][part]
            return point(name, x+w/2, y+h/2)

        with self.fixture.shell_session():
            self.ready()
            self.call("page", "layoutstudio")
            wait(self.state, lambda s: s.get("studio") == [B, B, "layoutstudio", B], "studio")
            time.sleep(.4)
            initial = self.state()
            start = center(initial, B, "stats")
            # A gap above A must cancel a cross-output transfer.
            self.drag(start, point(A, 300, -90))
            self.assertEqual(self.state()["values"], initial["values"])
            self.drag(start, point(A, 740, 410))
            moved = wait(self.state, lambda s: not s["values"][B]["stats"]["enabled"]
                         and s["values"][A]["stats"]["position"] == "custom", "drag B -> A")
            self.assertEqual(moved["studio"], [B, A, "layoutstudio", A])
            self.assertEqual(moved["values"][A]["stats"]["orientation"], "column")
            rect = moved["windows"][A]["panels"]["stats"]
            self.assertLessEqual(abs(rect[0] + rect[2]/2 - 740), 24)
            self.assertLessEqual(abs(rect[1] + rect[3]/2 - 410), 24)
            for coordinate in rect[:2]:
                self.assertEqual(coordinate % moved["values"][A]["grid"]["size"], 0)
            for redo, expected in (("false", initial), ("true", moved)):
                self.call("replay", redo)
                self.assertEqual(self.state()["values"], expected["values"])
            self.drag(center(moved, B, "island"), point(A, 1395, 550))
            after = wait(self.state, lambda s: s["values"][A]["island"]["position"] == "right",
                         "snap island to A right")
            self.assertFalse(after["values"][B]["island"]["enabled"])
            self.assertEqual(after["values"][B]["bar"], initial["values"][B]["bar"])
            self.assertNotRegex(self.fixture.shell_log.read_text(), r"ReferenceError|TypeError|Binding loop|Unable to assign")

    def test_desktop_input_and_delayed_feedback(self):
        f = self.fixture
        # The private nmcli fixture completes after its initiating popup closes.
        nmcli = f.shell_log.parent / "bin/nmcli"
        self.assertEqual(os.readlink(nmcli), "/bin/false")
        nmcli.unlink()
        nmcli.write_text("#!/bin/sh\ncase \"$*\" in *fixture*) sleep .5;; esac\nexit 1\n")
        nmcli.chmod(0o700)
        with f.shell_session():
            initial = self.ready()
            time.sleep(.45)
            panels = self.state()["windows"][B]["panels"]
            for i, part in enumerate(("clock", "stats"), 1):
                x, y, w, h = panels[part]
                self.click(x+w/2, y+h/2)
                self.assertEqual(self.state()["clicks"], i, "passive " + part)
            self.call("editHere", "true")
            s = wait(self.state, lambda s: s["windows"][B]["edit"], "enter edit mode on B")
            self.assertFalse(s["windows"][A]["edit"])
            x, y, w, h = panels["clock"]
            self.drag([x+w/2, y+h/2], [320, 480])
            moved = wait(self.state, lambda s: s["values"][B]["clock"]["position"] == "custom",
                         "physical move")
            self.assertEqual(initial["values"][A], moved["values"][A])
            self.call("editHere", "false")
            self.call("handoff", "launcher")
            wait(self.state, lambda s: s.get("launcher") == B, "second dock launcher")
            self.call("page", "bar")
            wait(self.state, lambda s: s["studio"][:3] == [B, B, "bar"], "bar settings")
            self.call("handoff", "calendar")
            wait(self.state, lambda s: s["calendar"] == B and not s["studio"], "settings to calendar")
            self.call("handoff", "network")
            wait(self.state, lambda s: s["network"] == B, "second network popup")
            self.call("handoff", "async")
            wait(self.state, lambda s: s["osd"] == B and s["studio"][:2] == [A, A] and not s["network"],
                 "delayed network OSD uses origin even after opening settings on A")
            self.assertNotRegex(f.shell_log.read_text(), r"ReferenceError|TypeError|Binding loop|Unable to assign")

    def test_one_reader_and_countdown_for_two_bars(self):
        f = self.fixture
        directory = f.shell_log.parent
        starts = directory / "cava-starts"
        cava = directory / "bin/cava"
        self.assertEqual(os.readlink(cava), "/bin/false")
        cava.unlink()
        cava.write_text('#!/bin/sh\necho $$ >> "$HOME/cava-starts"\necho "42;2;3;4;5;6;7;8;9;"\nexec /bin/sleep 120\n')
        cava.chmod(0o700)
        service = Path(f.shell).with_name("CavaService.qml")
        service.write_text(service.read_text().replace("/tmp/qs-cava", str(directory / "cava")))
        inject(Path(f.shell), "    id: rootShell\n", """
    property var mockPlaying: QtObject { property bool isPlaying: true }
    IpcHandler {
        target: "sharedqa"
        function start(): bool {
            if (!Dependencies.ready) return false
            Dependencies.found = Object.assign({}, Dependencies.found, {cava:true})
            for (const o of Quickshell.screens) {
                MonitorLayouts.patch(o,"bar",{enabled:true,style:"dynamic",position:"top",
                    moduleOrder:{left:["mpris"],center:["clock"],right:["network"]}})
            }
            MonitorLayouts.patch(rootShell.second,"island",{enabled:true,position:"left"})
            for (const view of BarMediaService.views) view.player = rootShell.mockPlaying
            return true
        }
        function hide(name: string): void {
            const output = Quickshell.screens.find(o => o.name === name)
            MonitorLayouts.patch(output, "bar", {enabled:false})
        }
        function state(): string {
            return JSON.stringify({
                subscribers:CavaService.views.filter(v => v.subscribed).length,
                level:CavaService.bars[0],
                timers:IslandService.views.filter(v => v.timerShown).map(v => v.timerText)
            })
        }
    }
""")
        def state():
            return json.loads(f.call("state", target="sharedqa"))

        with f.shell_session():
            wait(self.state, lambda s: s.get("writable"), "profiles")
            wait(lambda: f.call("start", target="sharedqa"), lambda s: s == "true", "two media views")
            self.assertEqual(f.call("start", "90", target="timer"), "true")
            s = wait(state, lambda s: s["subscribers"] == 2 and s["level"] == 42 and len(s["timers"]) == 2,
                     "two subscribers on one reader and two timer views")
            self.assertEqual(len(set(s["timers"])), 1)
            self.assertEqual(f.call("pause", target="timer"), "true")
            self.assertEqual(f.call("status", target="timer"), "paused")
            f.call("hide", A, target="sharedqa")
            wait(state, lambda s: s["subscribers"] == 1 and s["level"] == 42 and len(s["timers"]) == 1,
                 "one remaining subscriber")
            f.call("hide", B, target="sharedqa")
            wait(state, lambda s: s["subscribers"] == 0 and s["level"] == 0 and len(s["timers"]) == 1,
                 "reader stopped while the detached island keeps its timer")
            self.assertEqual(len(starts.read_text().splitlines()), 1)
            f.call("cancel", target="timer")
            self.assertEqual(state()["timers"], [])
            self.assertNotRegex(f.shell_log.read_text(), r"ReferenceError|TypeError|Binding loop|Unable to assign")

    def test_scoped_inspector_sliders(self):
        f = self.fixture
        folder = Path(f.shell).parent / "controlcenter"
        inject(folder / "CCDockPage.qml", "    id: dockPage\n",
               "    readonly property alias qaSlider: sizeSlider")
        inject(folder / "CCWidgetsPage.qml", "        id: sizeRow\n",
               "        readonly property alias qaSlider: widgetScale")
        inject(folder / "CCWidgetsPage.qml", "    id: pageWidgets\n",
               "    readonly property var qaSlider: clockSize.qaSlider")
        inject(Path(f.shell), "    id: rootShell\n", """
    IpcHandler {
        target: "handleqa"
        function points(): string {
            const slider = controlCenter.activePage.qaSlider, handle = slider.handle
            const pt = handle.mapToItem(controlCenter.contentItem, handle.width/2, handle.height/2)
            const end = slider.mapToItem(controlCenter.contentItem, slider.width * 0.6, slider.height/2)
            return JSON.stringify([pt.x,pt.y,end.x,end.y])
        }
    }
""")
        with f.shell_session():
            initial = self.ready()
            for page, part, key in (("dock", "dock", "iconSize"), ("widgets", "clock", "scale")):
                self.call("page", page)
                wait(self.state, lambda s: s["studio"][:3] == [B, B, page], page)
                time.sleep(.45)
                x, y, tx, ty = json.loads(f.call("points", target="handleqa"))
                self.drag([x, y], [tx, ty])
                s = wait(self.state, lambda s: s["values"][B][part][key] != initial["values"][B][part][key],
                         "apply the slider to B")
                self.assertEqual(s["values"][A], initial["values"][A])
                self.assertEqual(s["studio"][:3], [B, B, page])
            self.assertNotRegex(f.shell_log.read_text(), r"ReferenceError|TypeError|Binding loop|Unable to assign")

    def test_disconnect_during_widget_inspector_drag(self):
        f = self.fixture
        page = Path(f.shell).parent / "controlcenter/CCWidgetsPage.qml"
        inject(page, "import QtQuick\n", "import Quickshell.Io")
        inject(page, "        id: sizeRow\n", "        readonly property alias qaSlider: widgetScale")
        inject(page, "    id: pageWidgets\n", """
    IpcHandler {
        target: "sliderqa"
        function state(): string {
            const slider = clockSize.qaSlider, handle = slider.handle
            const pt = handle.mapToItem(pageWidgets.cc.contentItem, handle.width/2, handle.height/2)
            return JSON.stringify({pressed:slider.pressed,x:pt.x,y:pt.y,value:slider.value,scale:WidgetConfig.clockScale})
        }
    }
""")
        def slider():
            return json.loads(f.call("state", target="sliderqa"))

        with f.shell_session():
            f.call("focusOn", A)
            f.call("open", "widgets", target="controlcenter")
            initial = wait(self.state, lambda s: s["studio"][:3] == [A, A, "widgets"], "widgets on A")
            time.sleep(.4)
            x, y = json.loads(self.call("button", "0", B))
            self.click(720+x, 220+y)
            wait(self.state, lambda s: s["studio"][:3] == [A, B, "widgets"], "edit B from A")
            start = slider()
            self.pointer_event(1, round(720+start["x"]), round(220+start["y"]), 2120, 1280)
            self.pointer_event(2, 0x110, 1)
            wait(slider, lambda s: s["pressed"], "grip pressed")
            self.pointer_event(1, round(760+start["x"]), round(220+start["y"]), 2120, 1280)
            f.run_sway("output", B, "disable")
            wait(self.state, lambda s: s["count"] == 1 and s["studio"][:2] == [A, A], "unplug B during drag")
            self.pointer_event(1, round(start["x"]+120), round(start["y"]), 1400, 900)
            self.pointer_event(2, 0x110, 0)
            end = wait(slider, lambda s: not s["pressed"], "grip released")
            self.assertEqual(start["scale"], end["scale"])
            self.assertEqual(end["value"], end["scale"])
            self.assertEqual(initial["values"][A]["clock"]["scale"], self.state()["values"][A]["clock"]["scale"])
            self.assertFalse(self.layout.exists())
            self.assertNotRegex(f.shell_log.read_text(), r"ReferenceError|TypeError|Binding loop|Unable to assign")

    def test_display_picker_with_legacy_defaults(self):
        def press(group, key):
            point = json.loads(self.call("button", str(group), key))
            self.assertEqual(len(point), 2)
            self.click(*point)

        f = self.fixture
        with f.shell_session():
            f.call("focusOn", A)
            self.call("studioOn", B)
            initial = wait(self.state, lambda s: s["writable"] and s["studio"] == [B, B, "layoutstudio", B]
                           and s["windows"][A]["dock"] and not s["windows"][B]["dock"], "legacy focus dock")
            time.sleep(.45)
            for screen in (A, B):
                press(0, screen)
                wait(self.state, lambda s: s["studio"] == [B, screen, "layoutstudio", screen],
                     f"inspect {screen} while the window stays on B")
            self.assertFalse(self.layout.exists(), "selection alone must not migrate legacy settings")
            press(1, "dock")
            s = wait(self.state, lambda s: all(w["dock"] for w in s["windows"].values()), "add a second dock")
            self.assertEqual(initial["values"][A], s["values"][A])
            press(1, "island")
            s = wait(self.state, lambda s: s["values"][B]["island"]["enabled"], "separate island on B")
            self.assertEqual(initial["values"][A], s["values"][A])
            f.call("focusOn", B)
            s = wait(self.state, lambda s: s["focus"] == B, "focus moved after editing")
            self.assertTrue(all(w["dock"] for w in s["windows"].values()))
            self.assertEqual(s["values"][A], initial["values"][A])
            self.assertNotRegex(f.shell_log.read_text(), r"ReferenceError|TypeError|Binding loop|Unable to assign")

    def test_profile_reload_and_open_popup_migration(self):
        f = self.fixture
        with f.shell_session():
            initial = self.ready()
            self.call("target")
            wait(lambda: json.loads(self.layout.read_text()), lambda j: bool(j.get("targetId")), "saved profile")
            saved = self.layout.read_bytes()
            for screen in (A, B, A):
                self.call("systemOn", screen)
                s = wait(self.state, lambda s: s["system"] == screen and s["card"][2] > 100,
                         f"retarget the open System Monitor to {screen}")
                self.assertEqual(s["focus"], A)
            self.call("systemOn", A)
            wait(self.state, lambda s: not s["system"], "dismiss only from the same output")
            for screen in (B, A, B):
                self.call("studioOn", screen)
                wait(self.state, lambda s: s["studio"] == [screen, screen, "layoutstudio", screen],
                     f"retarget the open Layout Studio to {screen}")
            self.layout.write_bytes(b'{"version":')
            wait(self.state, lambda s: not s["writable"], "protect damaged settings")
            self.call("changeRail")
            s = wait(self.state, lambda s: s["osd"] == B, "save error on the editing screen")
            self.assertEqual(s["values"], initial["values"])
            self.assertEqual(self.layout.read_bytes(), b'{"version":')
            self.layout.write_bytes(saved)
            wait(self.state, lambda s: s["writable"], "repaired profile")
            self.call("changeRail")
            s = wait(self.state, lambda s: s["values"][B]["bar"]["position"] == "left", "edits resumed")
            self.assertEqual(s["values"][A], initial["values"][A])
            self.assertNotRegex(f.shell_log.read_text(), r"ReferenceError|TypeError|Binding loop|Unable to assign")

    def test_metadata_scale_and_connector_change(self):
        f = self.fixture
        requests = []
        outputs = {
            A: {"model": "Desk", "serial": "A", "logical": {"scale": 1}},
            B: {"model": "Portrait", "serial": "B", "logical": {"scale": 1.5}},
        }

        class Snapshot(socketserver.StreamRequestHandler):
            def handle(self):
                requests.append(json.loads(self.rfile.readline()))
                self.wfile.write((json.dumps({"Ok": {"Outputs": outputs}}) + "\n").encode())

        server = socketserver.UnixStreamServer(f.env["NIRI_SOCKET"], Snapshot)
        self.addCleanup(server.server_close)
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        self.addCleanup(worker.join)
        self.addCleanup(server.shutdown)

        with f.shell_session():
            self.call("stream")
            wait(self.state, lambda s: s["windows"][B]["id"] == "edid:Portrait:B", "serial snapshot")
            self.ready()
            self.call("target")
            initial = self.state()
            wait(lambda: json.loads(self.layout.read_text()), lambda j: j["targetId"] == "edid:Portrait:B",
                 "persistent hardware selection")
            saved = self.layout.read_bytes()
            outputs[B]["logical"]["scale"] = 1.25
            f.run_sway("output", B, "scale 1.25 position -864 -220")
            s = wait(self.state, lambda s: s["windows"][B]["scale"] == 1.25
                     and s["windows"][B]["width"] == 864 and s["windows"][B]["height"] == 1536
                     and s["windows"][B]["panelScreen"] == B
                     and s["windows"][B]["panels"]["island"][1] > 1400, "resize and fractional scale on the original output")
            self.assertEqual(s["values"], initial["values"])
            self.assertEqual(s["windows"][B]["panelScreen"], B)
            for part in ("stats", "clock", "island", "bar", "dock"):
                x, y, w, h = s["windows"][B]["panels"][part]
                self.assertTrue(min(x, y) >= 0 and min(w, h) > 0 and x+w <= 864 and y+h <= 1536,
                                (part, x, y, w, h))
            # Exercise the recovery on newer Qt too: simulate a native screen
            # reassignment without changing the model or the saved profile.
            self.assertEqual(self.call("simulateMisplacedBar"), A)
            restored = wait(self.state, lambda s: s["windows"][B]["panelScreen"] == B,
                            "restore a misplaced surface to its own output")
            self.assertEqual(restored["values"], initial["values"])
            self.assertEqual(saved, self.layout.read_bytes())
            self.assertEqual(set(requests), {"Outputs"})
            self.assertGreaterEqual(len(requests), 2)

        # The same two panels trade connectors before startup. The profile,
        # shortcut destination and normalized placement follow the serial.
        outputs[A], outputs[B] = outputs[B], outputs[A]
        outputs[A]["logical"], outputs[B]["logical"] = outputs[B]["logical"], outputs[A]["logical"]
        with f.shell_session():
            self.call("stream")
            s = wait(self.state, lambda s: s.get("writable") and s["target"] == A
                     and s["windows"][A]["id"] == "edid:Portrait:B"
                     and s["windows"][A]["panels"]["bar"][0] > 1300, "return on a different connector")
            self.assertEqual(s["values"][A], initial["values"][B])
            self.assertEqual(s["values"][B], initial["values"][A])
            self.assertEqual(saved, self.layout.read_bytes())
            self.assertNotRegex(f.shell_log.read_text(), r"ReferenceError|TypeError|Binding loop|Unable to assign")

    def test_profile_return_and_input_masks(self):
        f = self.fixture
        with f.shell_session():
            self.ready()
            self.call("target")
            self.call("feedback")
            for index, (x, y) in enumerate([(360, 640), (710, 4), (40, 1260), (360, 1195), (1, 100)], 1):
                self.click(x, y)
                self.assertEqual(self.state()["clicks"], index, (x, y))
            f.call("toggle", target="calendar")
            initial = wait(self.state, lambda s: s.get("calendar") == B, "chosen shortcut output")
            wait(lambda: json.loads(self.layout.read_text()), lambda j: bool(j.get("targetId")), "saved target")
            saved = self.layout.read_bytes()
            f.run_sway("output", B, "disable")
            s = wait(self.state, lambda s: s.get("count") == 1 and not s["calendar"] and s["services"] == [1]*4,
                     "release profile and all subscriptions")
            self.assertEqual(s["target"], A)
            self.assertEqual(s["values"][A]["island"], initial["values"][B]["island"])
            self.assertEqual(s["values"][A]["dock"], initial["values"][A]["dock"])
            f.run_sway("output", B, "enable")
            wait(self.state, lambda s: s.get("count") == 2 and s["services"] == [2]*4 and s["target"] == B
                 and s["values"] == initial["values"] and not s["calendar"], "profile restoration")
            self.assertEqual(saved, self.layout.read_bytes())
        with f.shell_session():
            wait(self.state, lambda s: s.get("values") == initial["values"] and s["target"] == B, "fresh process")
            self.assertEqual(saved, self.layout.read_bytes())
