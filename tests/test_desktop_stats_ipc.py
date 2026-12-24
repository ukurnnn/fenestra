"""Real shell entry point, synthetic telemetry, private display and bus only.

FENESTRA_TEST_IPC=1 enables the matrix. FENESTRA_STATS_FRAMES optionally
captures the real (uncropped) compositor output for visual inspection with grim.
"""
import itertools
import json
import os
from pathlib import Path
import subprocess
import time
import unittest

import test_bar_edges_ipc as display

SYNTHETIC = '''pragma Singleton
import QtQuick
Item {
    property real cpuUsage: 23
    property int sampleCount: 90
    property int ramUsedMb: 9175
    property int ramTotalMb: 16384
    readonly property real ramUsage: ramTotalMb > 0 ? 100 * ramUsedMb / ramTotalMb : 0
    property real cpuTemp: -1
    readonly property bool tempAvailable: false
    readonly property int historyLimit: 60
    property var cpuHistory: Array.from({length:60}, (_,i) => i===59 ? 23 : 21 + Math.abs((i*7)%29 - 14) + (i%13===0 ? 36 : 0))
    property var ramHistory: Array.from({length:60}, (_,i) => i===59 ? ramUsage : 43 + Math.floor(i/6) + (i%12<4 ? 4 : 0))
    property var tempHistory: []
}
'''

# Hooks apply only to the disposable copy. The panel and all renderers are the
# same ones opened by the normal `qs` shell; output is not an HTML/QML mockup.
HOOK = '''
    PanelWindow {
        anchors { top:true; bottom:true; left:true; right:true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "fenestra-stats-fixture-background"
        mask: Region {}
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position:0; color:"#33465d" }
                GradientStop { position:0.65; color:"#142035" }
                GradientStop { position:1; color:"#35405a" }
            }
        }
    }
    IpcHandler {
        target: "statsqa"
        function configure(theme:string, mode:string, direction:string, scale:real, zoom:real, lang:string): void {
            Theme.uiStyle = theme; Theme.sheenEnabled = false
            WidgetConfig.setStatsMode(mode); WidgetConfig.setStatsOrientation(direction)
            WidgetConfig.setStatsScale(scale); FontConfig.setScale(zoom); I18n.select(lang)
        }
        function position(value:string): void { WidgetConfig.setStatsPosition(value) }
        function lightPalette(): void {
            Theme.matugenColors = Object.assign({}, Theme.matugenColors, {bg:"#f5f1ed", fg:"#242329",
                fgMuted:"#56505b", surface:"#eae5e2", surface1:"#d6cfce", accent:"#285989", accent2:"#81404d"})
        }
        function baseline(): void { SystemStats.sampleCount = 1; SystemStats.cpuHistory = [0]; SystemStats.cpuUsage = 0 }
        function empty(): void { SystemStats.cpuHistory = []; SystemStats.ramHistory = []; SystemStats.ramTotalMb = 0 }
        function peak(): void { SystemStats.sampleCount = 3; SystemStats.cpuUsage = 100; SystemStats.cpuHistory = [0,100,100]; SystemStats.ramTotalMb = 2048000; SystemStats.ramUsedMb = 2048000; SystemStats.ramHistory = [100,100] }
        function moveAndResize(): void {
            WidgetConfig.setEditMode(true)
            statsPanel.beginDrag(50,50); statsPanel.moveDrag(20000,20000); statsPanel.endDrag()
            statsPanel.beginResize("tl",100,100); statsPanel.moveResize(125,125); statsPanel.endResize()
            WidgetConfig.setEditMode(false)
        }
        function read(): string {
            const p = statsPanel, labels=[], cells=[], plots=[], dials=[], contrasts=[]
            function walk(i) {
                if (!i || !i.visible) return
                if (typeof i.onWallpaper === 'boolean' && typeof i.number === 'string') {
                    const rect = i.mapToItem(p.contentItem,0,0,i.width,i.height)
                    cells.push([i.label,i.number,i.detail,[rect.x,rect.y,rect.width,rect.height]])
                }
                if (typeof i.paintedWidth === 'number' && typeof i.text === 'string' && i.text) {
                    // Use the actually painted glyph run, even for a right-aligned face.
                    const rect = i.mapToItem(p.contentItem,i.horizontalAlignment === Text.AlignRight ? i.width-i.paintedWidth : 0,0,i.paintedWidth,i.paintedHeight)
                    labels.push([i.text,[rect.x,rect.y,rect.width,rect.height],i.paintedWidth,i.width])
                    if (WidgetConfig.statsMode !== "minimal") {
                        const fill = i.parent.readingFill ?? i.parent.parent.readingFill ?? Theme.bg
                        const a = Theme.luminance(i.color), b = Theme.luminance(fill)
                        contrasts.push((Math.max(a,b)+0.05)/(Math.min(a,b)+0.05))
                    }
                }
                if (typeof i.progress === 'number' && typeof i.stroke === 'number') {
                    const r = i.mapToItem(p.contentItem,0,0,i.width,i.height)
                    dials.push([r.x,r.y,r.width,r.height])
                }
                if (typeof i.inset === 'number' && i.points && typeof i.points.length === 'number')
                    plots.push(i.points.map(pt => [pt.x,pt.y]))
                if (i.children) for (const child of i.children) walk(child)
            }
            walk(p.contentItem)
            return JSON.stringify({style:Theme.renderStyle,mode:WidgetConfig.statsMode,direction:WidgetConfig.statsOrientation,
                scale:WidgetConfig.statsScale,zoom:FontConfig.scale,lang:I18n.language,position:WidgetConfig.statsPosition,
                edge:[p.leftReserve,p.topReserve,p.rightReserve,p.bottomReserve], output:[p.width,p.height],
                surface:[p.resolveX(),p.resolveY(),p.surfaceWidth,p.surfaceHeight], light:Theme.materialLight,cells,labels,plots,dials,contrasts})
        }
    }
'''


def stage(fixture):
    shell = Path(fixture.shell).parent
    (shell / "SystemStats.qml").write_text(SYNTHETIC)
    settings = {
        "ui-style": {"sheenEnabled": False, "uiStyle": "glass"},
        "widget-config": {"clocksEnabled": False, "statsEnabled": True,
                          "statsMode": "rings", "statsPosition": "top-left"},
        "dock-config": {"enabled": False},
    }
    for name, changes in settings.items():
        config = json.loads((shell / (name + ".default.json")).read_text())
        (shell / (name + ".json")).write_text(json.dumps({**config, **changes}))
    (shell / "language.json").write_text('{"language":"en"}')
    display.inject(Path(fixture.shell), "    id: rootShell\n", HOOK)


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland/qs")
class DesktopStatsIpc(unittest.TestCase):
    def test_faces_and_preferences(self):
        fixture = display.BarEdgesTests()
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()  # rejects the primary compositor or login bus
        stage(fixture)

        def call(*args):
            return fixture.call(*map(str, args), target="statsqa")

        def read():
            return json.loads(call("read"))

        def configure(style, face, layout, font=1, scale=1, lang="en"):
            call("configure", style, face, layout, scale, font, lang)
            requested = (style, face, layout, scale, font, lang)
            def settled(state):
                return (len(state["cells"]) == 2 and
                        tuple(state[key] for key in ("style", "mode", "direction", "scale", "zoom", "lang")) == requested)
            return display.until(read, settled, str(requested))

        def verify_geometry(state):
            if state["mode"] != "minimal":
                self.assertGreaterEqual(min(state["contrasts"]), 4.5)
            self.assertFalse(display.overlaps(state["cells"][0][3], state["cells"][1][3]))
            for text, rect, painted, width in state["labels"]:
                self.assertTrue(display.within(rect, state["surface"], 1.6), (text, rect, state["surface"]))
                self.assertLessEqual(painted, width + 1.6, (text, painted, width))
                for dial in state["dials"]:
                    self.assertFalse(display.overlaps(dial, rect), (text, rect, dial))

        out = os.environ.get("FENESTRA_STATS_FRAMES")
        if out:
            Path(out).mkdir(parents=True, exist_ok=True)

        def screenshot(stem):
            if out:
                # Wait for the compositor's presentation of the inspected Qt scene.
                time.sleep(.10)
                subprocess.run(["grim", str(Path(out) / (stem + ".png"))], env=fixture.env, check=True, timeout=8)

        styles = ("glass", "material", "classic")
        faces = ("rings", "graph", "minimal")
        with fixture.shell_session():
            for style, face, layout, font, scale in itertools.product(styles, faces, ("row", "column"), (1, 1.5), (.7, 1, 1.8)):
                with self.subTest(style=style, mode=face, layout=layout, font=font, scale=scale):
                    lang = "en" if font == 1 else "ru"
                    state = configure(style, face, layout, font, scale, lang)
                    names = ("Processor", "Memory") if lang == "en" else ("Процессор", "Память")
                    self.assertEqual([x[:2] for x in state["cells"]], [[names[0], "23"], [names[1], "56"]])
                    capacity = "9.0 / 16.0 GiB" if lang == "en" else "9,0 / 16,0 ГиБ"
                    self.assertEqual(state["cells"][1][2], capacity)
                    verify_geometry(state)
                    self.assertEqual(len(state["dials"]), 2 if face == "rings" else 0)
                    self.assertEqual(len(state["plots"]), 2 if face == "graph" else 0)
                    for points in state["plots"]:
                        self.assertEqual(len(points), 60)
                    if scale == 1 and layout == "row":
                        screenshot(style + "-" + face + "-dark-" + str(font))

            call("peak")
            state = configure("glass", "rings", "row", font=1.5, scale=1.8, lang="ru")
            self.assertTrue(all(x[1] == "100" for x in state["cells"]))
            verify_geometry(state)
            # Two real samples should occupy two adjacent slots, not the whole plot.
            state = configure("glass", "graph", "row")
            for points in state["plots"]:
                self.assertEqual(len(points), 2)
                self.assertLess(points[-1][0] - points[0][0], 5)

            call("lightPalette")
            for style in styles:
                for face in faces:
                    state = configure(style, face, "column", font=1.5, scale=1.8, lang="ru")
                    self.assertTrue(state["light"])
                    verify_geometry(state)
                    for zoom in (1, 1.5):
                        state = configure(style, face, "row", font=zoom, scale=1, lang="ru")
                        verify_geometry(state)
                        screenshot(style + "-" + face + "-light-" + str(zoom))
            for corner in ("top-left", "top-right", "bottom-right", "bottom-left"):
                call("position", corner)
                state = display.until(read, lambda st: st["position"] == corner, corner)
                verify_geometry(state)
                x, y, w, h = state["surface"]
                left, top, right, bottom = state["edge"]
                self.assertAlmostEqual(x, left if corner.endswith("left") else state["output"][0] - right - w, delta=1)
                self.assertAlmostEqual(y, top if corner.startswith("top") else state["output"][1] - bottom - h, delta=1)

            call("moveAndResize")
            state = read()
            self.assertEqual(state["position"], "custom")
            self.assertLess(state["scale"], 1.8)
            self.assertTrue(display.within(state["surface"], [0, 0, *state["output"]]))
            call("baseline")
            state = configure("classic", "graph", "row")
            self.assertEqual(state["cells"][0][1:3], ["—", ""])
            self.assertEqual(state["plots"][0], [])
            call("empty")
            state = configure("material", "graph", "column")
            self.assertTrue(all(x[1] == "—" and not x[2] for x in state["cells"]))
            self.assertEqual(state["plots"], [[], []])

        relevant = r"(?:MetricReadout|MetricGraphWidget|MetricRingWidget|MinimalStatsWidget|StatsPanel)\.qml:\d+:.*"
        self.assertNotRegex(fixture.log.read_text(), relevant + r"(?:Error|Binding loop|Cannot assign|undefined)")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
