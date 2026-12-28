"""Large pin sets must remain clickable at all four edges on a private display."""
import itertools
import json
import os
import shutil
import subprocess
import time
from pathlib import Path
import unittest

import test_bar_edges_ipc as bar
from wayland_pointer import VirtualPointer


SHELL_HOOK = """
    IpcHandler {
        target: "pinqa"
        function select(edge: string, barEdge: string): void {
            Theme.sheenEnabled = false
            BarConfig.setPosition(barEdge)
            DockConfig.setPosition(edge)
        }
        function appearance(style: string, scale: real): void {
            Theme.setUiStyle(style)
            FontConfig.setScale(scale)
        }
        function reveal(): void { dock.revealed = true; dock.cancelHide() }
        function motion(on: bool): void { Theme.sheenEnabled = on }
        function hoverPin(index:real): void { dock.hoverPin(index) }
        function menu(): void { dock.openActions() }
        function reduced(on:bool): void { Theme.motionProfile = on ? "reduced" : "standard" }
        function manualAppearance(light: bool, density: real): void {
            // The test starts from a fully persisted manual style. Use the
            // real slider setter (including its save debounce) rather than
            // writing unsaved fields after separate style/profile saves.
            if (Math.abs(Theme.glassOpacity - density) > 0.001)
                Theme.setGlassOpacity(density)
            Theme.matugenColors = light
                ? {bg:"#eff1f5",surface:"#e6e9ef",surface1:"#ccd0da",fg:"#4c4f69",fgMuted:"#5c5f77",accent:"#1e66f5"}
                : {bg:"#1e1e2e",surface:"#313244",surface1:"#45475a",fg:"#cdd6f4",fgMuted:"#a6adc8",accent:"#89b4fa"}
        }
        function clearPins(): void { DockConfig.pinnedApps = [] }
        function glyphState(): string { return JSON.stringify(dock.glyphReadingState()) }
        function state(): string { return JSON.stringify(dock.pinState()) }
        function beginFrames(): void { dock.beginPaintFrames() }
        function endFrames(): string { return JSON.stringify(dock.endPaintFrames()) }
        function roll(amount: int): void { dock.rollPins(amount) }
        function rollCue(amount: int): void { dock.rollCue(amount) }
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
                 viewport: bounds(pinsView), crowded: pinsView.crowded, menu:actions.visible,
                 tracking:root.tracking, hover:dockHover.hovered, pointerAxis:root.pointerAxis,
                 motion:Theme.motionEnabled, profile:Theme.motionProfile, zoomOn:root.zoomEnabled,
                 zoom:Array.from({length:Math.min(dockIcons.count, 5)}, (_,i) => {
                    const item = dockIcons.itemAt(i)
                    return [item.axis,item.expansion,item.push]
                 }),
                 ready: root.revealProgress >= 0.999,
                 painted: Array.from({length:dockIcons.count}, (_, i) => {
                    const item = dockIcons.itemAt(i), art = item.qaArt
                    const rect = art.mapToItem(root.contentItem, 0, 0, art.width, art.height)
                    const axis = vertical ? rect.y : rect.x
                    const size = vertical ? rect.height : rect.width
                    const viewport = bounds(pinsView)
                    // Partial pins remain in the Flickable's own clip.
                    const clipped = pinsView.crowded && art.parent === item
                    const start = clipped ? Math.max(axis, viewport[vertical?1:0]) : axis
                    const end = clipped ? Math.min(axis+size, viewport[vertical?1:0]+viewport[vertical?3:2]) : axis+size
                    return end > start && art.visible ? {start:start,end:end,
                        rect:[rect.x,rect.y,rect.width,rect.height],expansion:item.expansion} : null
                 }).filter(Boolean),
                 previous: previousCue.visible, next: nextCue.visible,
                 previousRect: bounds(previousCue), nextRect: bounds(nextCue),
                 cuesPassive: !previousCue.enabled && !nextCue.enabled,
                 offset: pinsView.offset, remaining: pinsView.maxOffset - pinsView.offset,
                 first: dockIcons.count ? bounds(dockIcons.itemAt(0)) : [],
                 last: dockIcons.count ? bounds(dockIcons.itemAt(dockIcons.count-1)) : [] }
    }
    property bool qaPaintRecording: false
    property var qaPaintStats: null
    function beginPaintFrames() {
        qaPaintStats = {samples:0, minGap:100000, maxOverflow:0, maxCrossOverflow:0}
        qaPaintRecording = true
    }
    function endPaintFrames() {
        qaPaintRecording = false
        return qaPaintStats
    }
    FrameAnimation {
        running: root.qaPaintRecording
        onTriggered: {
            const state = root.pinState()
            if (!state.ready || state.painted.length === 0) return
            const axis = root.vertical ? 1 : 0, cross = 1-axis
            const bounds = state.crowded ? state.viewport : state.surface
            const lo = bounds[axis], hi = lo+bounds[axis+2]
            const crossLo=state.usable[cross], crossHi=crossLo+state.usable[cross+2]
            const stats = root.qaPaintStats
            let prev = lo
            for (const art of state.painted) {
                stats.maxOverflow = Math.max(stats.maxOverflow, lo-art.start, art.end-hi)
                stats.minGap = Math.min(stats.minGap, art.start-prev)
                stats.maxCrossOverflow = Math.max(stats.maxCrossOverflow,
                    crossLo-art.rect[cross], art.rect[cross]+art.rect[cross+2]-crossHi)
                prev = art.end
            }
            stats.samples++
        }
    }
    function hoverPin(index) {
        const along = root.iconCellSize/2 + root.pitch * index
        pointer.mouseMove(pinsView, root.vertical ? pinsView.width/2 : along,
            root.vertical ? along : pinsView.height/2, 0, Qt.NoButton, Qt.NoModifier)
    }
    function openActions() {
        const pin = dockIcons.itemAt(2)
        pointer.mouseClick(pin, pin.width/2, pin.height/2, Qt.RightButton, Qt.NoModifier, 0)
    }
    function glyphReadingState() {
        function named(item, name) {
            if (!item) return null
            if (item.objectName === name) return item
            for (const child of item.children) {
                const match = named(child, name)
                if (match) return match
            }
            return null
        }
        const item = dockIcons.itemAt(0)
        const plate = named(item, "dockFallbackPlate")
        const glyph = named(item, root.launcherOnly ? "dockLauncherDot" : "dockFallbackGlyph")
        const ready = !!plate && !!glyph && plate.visible && glyph.visible && root.revealProgress >= 0.99
        if (!ready) return {ready:false}
        const face = dockSurface.glassFace
        const backgrounds = ["#000000", "#ffffff"].map(bg => Qt.tint(Qt.tint(bg, face), plate.color))
        const luminances = backgrounds.map(bg => Theme.luminance(bg))
        const ink = Theme.luminance(glyph.color)
        return {ready:true, manual:Theme.glassManual, density:Theme.glassOpacity, launcher:root.launcherOnly,
                outer:face.a, local:plate.color.a, ratio:Math.min(...backgrounds.map(bg => Theme.glassContrast(glyph.color,bg))),
                outsideInkRange:ink <= Math.min(...luminances) || ink >= Math.max(...luminances),
                light:Theme.luminance(Theme.bg)>0.179}
    }
    function rollPins(amount) {
        pointer.mouseWheel(dockSurface, dockSurface.width/2, dockSurface.height/2, 0, Qt.NoModifier, 0, amount, 0)
    }
    function rollCue(amount) {
        const cue = amount < 0 ? nextCue : previousCue
        const p = cue.mapToItem(dockSurface, cue.width/2, cue.height/2)
        pointer.mouseWheel(dockSurface, p.x, p.y, 0, Qt.NoModifier, 0, amount, 0)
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
        bar.inject(shell / "Dock.qml", "                    id: iconDelegate\n",
                   "                    readonly property Item qaArt: artwork\n")
        home = Path(fixture.env["HOME"])
        apps = Path(fixture.env["XDG_DATA_HOME"]) / "applications"
        apps.mkdir(parents=True, exist_ok=True)
        pins = [f"fenestra-qa-pin-{i:03}.desktop" for i in range(64)]
        marker = home / "picked-last-pin"
        for i, pin in enumerate(pins):
            target = marker if pin == pins[-1] else home / "picked-other-pin"
            # Force an actual missing app artwork path for the first pin;
            # its built-in fallback text must stay legible in Clear mode.
            missing_icon = f"Icon={home}/missing-fixture-icon.png\n" if i == 0 else ""
            (apps / pin).write_text(f"[Desktop Entry]\nType=Application\nName=QA pin {i}\n"
                                    f"{missing_icon}Exec=/usr/bin/touch {target}\nTerminal=false\n")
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

    def test_manual_clear_glyphs_keep_local_contrast(self):
        # Seed the complete current-version style *before* starting the
        # production watcher; no default seeding/migration or separate
        # profile save can race this test's first slider update.
        shell = self.config.parent
        style = shell / "ui-style.json"
        defaults = json.loads((shell / "ui-style.default.json").read_text())
        style.write_text(json.dumps(dict(defaults, uiStyle="glass", glassAdaptive=False,
                                         glassOpacity=0.5, glassPreset="", motionProfile="reduced",
                                         sheenEnabled=False)) + "\n")
        (shell / "matugen-colors.json").write_bytes((shell / "matugen-colors.default.json").read_bytes())
        with self.fixture.shell_session():
            self.select("top")
            for launcher in (False, True):
                if launcher:
                    self.call("clearPins")
                for light, density in itertools.product((False, True), (0.5, 0.55)):
                    # The slider's persisted 0.50/0.55 values map to real
                    # 0.10/0.19 optical opacity. The protection stays local.
                    outer = 0.1 if density == 0.5 else 0.19
                    with self.subTest(launcher=launcher, light=light, density=density):
                        self.call("manualAppearance", str(light).lower(), str(density))
                        self.call("reveal")
                        # Wait for the real debounced atomic write before
                        # another case changes the slider. An onLoaded echo
                        # now contains the same complete configuration.
                        bar.until(lambda: json.loads(style.read_text()),
                            lambda cfg: cfg["uiStyle"] == "glass" and cfg["glassAdaptive"] is False
                                and cfg["motionProfile"] == "reduced"
                                and abs(cfg["glassOpacity"] - density) < .001,
                            "manual slider persisted")
                        state = bar.until(lambda: json.loads(self.call("glyphState")),
                            lambda q: q.get("ready") and q["manual"] and q["launcher"] == launcher
                                and q["light"] == light and abs(q["density"]-density) < .001
                                and abs(q["outer"]-outer) < .006, "clear fallback glyph ready")
                        self.assertGreaterEqual(state["ratio"], 4.5, state)
                        self.assertTrue(state["outsideInkRange"], state)
                        self.assertGreater(state["local"], state["outer"], state)

    def test_continuous_magnification_fixed_cells_and_reduced_motion(self):
        config = json.loads(self.config.read_text())
        self.pins = self.pins[:5]
        self.config.write_text(json.dumps(dict(config, pinnedApps=self.pins)))
        with self.fixture.shell_session():
            for edge in bar.EDGES:
                self.select(edge)
                self.call("reduced", "false")
                self.call("motion", "true")
                initial = self.state()
                self.call("hoverPin", "2")
                zoom = bar.until(self.state, lambda q: q["zoom"][2][1] > .62, "peak zoom")
                self.assertEqual(zoom["viewport"], initial["viewport"])
                self.assertEqual(zoom["first"], initial["first"])
                self.assertEqual(zoom["last"], initial["last"])
                self.assertLess(zoom["zoom"][1][2], 0)
                self.assertGreater(zoom["zoom"][3][2], 0)
                self.assertGreater(zoom["zoom"][1][1], zoom["zoom"][0][1])
                self.call("hoverPin", "2.5")
                bar.until(self.state, lambda q: abs(q["zoom"][2][1]-q["zoom"][3][1]) < .02, "continuous midpoint")
                self.call("reduced", "true")
                bar.until(self.state, lambda q: all(a[1:] == [0,0] for a in q["zoom"]), "static")
            self.call("menu")
            self.assertTrue(self.state()["menu"])
        self.assertNotRegex(self.fixture.log.read_text(), "TypeError|ReferenceError|Binding loop")

    def _assert_painted_intervals(self, state):
        vertical = state["edge"] in ("left", "right")
        axis = 1 if vertical else 0
        # Crowded docks have dedicated overflow indicators, hence their
        # drawable area is narrower than the backing on the long axis.
        bounds = state["viewport"] if state["crowded"] else state["surface"]
        low, high = bounds[axis], bounds[axis] + bounds[axis+2]
        prev = low
        for art in state["painted"]:
            self.assertGreaterEqual(art["start"], prev - 0.75, state)
            self.assertLessEqual(art["end"], high + 0.75, state)
            self.assertGreaterEqual(art["start"], low - 0.75, state)
            prev = art["end"]
            # The perpendicular growth must still move into the desktop.
            rect = art["rect"]
            cross = 1 - axis
            self.assertGreaterEqual(rect[cross], state["usable"][cross]-1, state)
            self.assertLessEqual(rect[cross]+rect[cross+2],
                state["usable"][cross]+state["usable"][cross+2]+1, state)

    def test_magnification_painted_intervals_all_edges(self):
        config = json.loads(self.config.read_text())
        self.pins = self.pins[:6]
        self.config.write_text(json.dumps(dict(config, pinnedApps=self.pins, zoomPercent=100)))
        shell=self.config.parent
        (shell/"ui-style.json").write_bytes((shell/"ui-style.default.json").read_bytes())
        with self.fixture.shell_session():
            # The outer compositor and test shell are both disposable. Using
            # its real virtual pointer catches painted geometry, not only
            # synthetic setter targets or unscaled input-cell dimensions.
            pointer = VirtualPointer()
            self.addCleanup(pointer.close)
            for edge in bar.EDGES:
                with self.subTest(edge=edge):
                    initial = self.select(edge)
                    self.call("reduced", "false")
                    self.call("motion", "true")
                    initial = bar.until(self.state, lambda q:q["ready"] and q["motion"], "settled reveal")
                    vertical = edge in ("left", "right")
                    x,y,w,h = initial["viewport"]
                    extent = h if vertical else w
                    # Use actual screen size, including bar-reserved pixels.
                    sw,sh=json.loads(self.fixture.call("state"))["screen"]
                    def move(at):
                        xx = x+w/2 if vertical else x+at
                        yy = y+at if vertical else y+h/2
                        pointer.send(1,int(time.monotonic()*1000)&0xffffffff,
                                     round(xx),round(yy),sw,sh)
                        pointer.send(4); pointer.lib.wl_display_roundtrip(pointer.display)
                    self.call("beginFrames")
                    for pos in (28, extent-28, extent/2, 28, extent-28):
                        self.call("reveal")
                        move(pos)
                        # Assert the animation, including rapid retargets.
                        for j in range(5):
                            state=self.state()
                            self._assert_painted_intervals(state)
                            self.assertEqual(state["viewport"],initial["viewport"])
                            self.assertEqual(state["first"],initial["first"])
                            self.assertEqual(state["last"],initial["last"])
                            time.sleep(.025)
                        state=bar.until(self.state, lambda q:q["tracking"] and
                            max((a["expansion"] for a in q["painted"]), default=0) > .40,
                            "actual magnification")
                        self._assert_painted_intervals(state)
                    stats = json.loads(self.call("endFrames"))
                    self.assertGreater(stats["samples"], 10, stats)
                    self.assertGreaterEqual(stats["minGap"], -0.75, stats)
                    self.assertLessEqual(stats["maxOverflow"], 0.75, stats)
                    self.assertLessEqual(stats["maxCrossOverflow"], 1.0, stats)
            self.call("reduced","true")
            bar.until(self.state,lambda q: all(a[1:] == [0,0] for a in q["zoom"]),"static art")
        self.assertNotRegex(self.fixture.log.read_text(),"TypeError|ReferenceError|Binding loop")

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
            self.call("appearance","material","1")
            for edge in bar.EDGES:
                with self.subTest(edge=edge):
                    self.select(edge)
                    self.call("motion","true")
                    # Feed ordinary vertical mouse-wheel notches into the visible surface,
                    # not a direct assignment to a Flickable or a synthetic click signal.
                    self.call("roll", "12000")
                    bar.until(self.state, lambda q: bar.within(q["first"], q["viewport"])
                              and not q["previous"] and q["next"], "first pin reachable")
                    self.call("roll", "-12000")
                    bar.until(self.state, lambda q: bar.within(q["last"], q["viewport"])
                              and q["previous"] and not q["next"], "last pin reachable")
                    self.call("clickLast")
                    bar.until(self.marker.is_file, bool, "last desktop entry actually launched")
                    self.marker.unlink()
                    self.assertFalse((self.marker.parent / "picked-other-pin").exists())
            self.call("dragLast")
            bar.until(lambda: json.loads(self.config.read_text())["pinnedApps"],
                      lambda pins: pins[-3] == self.pins[-1], "dragging the last visible pin reorders it")
            self.call("shrink")
            bar.until(self.state, lambda q: q["count"] == 2 and q["surface"][3] < 180
                      and not q["crowded"] and not q["previous"] and not q["next"]
                      and all(bar.within(q[key], q["viewport"]) for key in ("first", "last")),
                      "short dock regains its natural size and both hit targets")

    def test_passive_scroll_cues_all_styles_and_edges(self):
        frames=os.getenv("FENESTRA_DOCK_CUE_FRAMES")
        if frames:
            Path(frames).mkdir(parents=True,exist_ok=True)
        with self.fixture.shell_session():
            if not self.select("top")["pointer"]:
                self.skipTest("QtTest required for wheel input")
            for style, scale, edge in itertools.product(("classic","material","glass"),(1,1.5),bar.EDGES):
                with self.subTest(style=style,scale=scale,edge=edge):
                    self.call("appearance",style,str(scale))
                    self.select(edge)
                    self.call("roll","12000")
                    start=bar.until(self.state,lambda q:q["crowded"] and q["cuesPassive"]
                                    and not q["previous"] and q["next"] and q["offset"]<=.5
                                    and bar.within(q["first"],q["viewport"]), "only trailing arrow at start")
                    self.assertFalse(bar.overlaps(start["nextRect"], start["viewport"]))
                    if frames and shutil.which("grim"):
                        time.sleep(.15)
                        subprocess.run(["grim",str(Path(frames)/f"{style}-{scale}-{edge}-start.png")],
                                       env=self.fixture.env,check=True,timeout=6)
                    # Wheel directly on the passive continuation hint.
                    self.call("rollCue","-480")
                    middle=bar.until(self.state,lambda q:q["previous"] and q["next"]
                                     and q["offset"]>.5 and q["remaining"]>.5,"both arrows mid-scroll")
                    self.assertFalse(bar.overlaps(middle["previousRect"], middle["viewport"]))
                    self.assertFalse(bar.overlaps(middle["nextRect"], middle["viewport"]))
                    self.call("rollCue","-12000")
                    bar.until(self.state,lambda q:q["previous"] and not q["next"]
                              and q["remaining"]<=.5 and bar.within(q["last"],q["viewport"]),
                              "only leading arrow at end and last pin unobstructed")
                    if frames and shutil.which("grim"):
                        time.sleep(.15)
                        subprocess.run(["grim",str(Path(frames)/f"{style}-{scale}-{edge}-end.png")],
                                       env=self.fixture.env,check=True,timeout=6)
                    self.call("rollCue","12000")
                    bar.until(self.state,lambda q:not q["previous"] and q["next"]
                              and q["offset"]<=.5,"leading cue does not consume wheel")
