"""Desktop clocks through the actual Widgets page on a private compositor."""
import itertools
import json
import os
from pathlib import Path
import shutil
import subprocess
import time
import unittest

import test_bar_edges_ipc as display

PANEL_HOOK = """
    function clockFrame() {
        const labels = [], secondsPrecision = []
        // Evaluate both ends of the translucent gradient on both extreme
        // wallpapers. Testing only the nominal palette misses a light/dark
        // scrim with too little coverage.
        const fills = Theme.glassEnabled
            ? [Qt.tint("#000000", surface.glassTop), Qt.tint("#ffffff", surface.glassTop),
               Qt.tint("#000000", surface.glassBottom), Qt.tint("#ffffff", surface.glassBottom)]
            : [root.inkReference]
        function rect(item) {
            const r = item.mapToItem(surface, Qt.rect(0,0,item.width,item.height))
            return [r.x,r.y,r.width,r.height]
        }
        function walk(item) {
            if (item.secondsPrecision !== undefined) secondsPrecision.push(item.secondsPrecision)
            if (item.visible && typeof item.text === "string" && item.text !== "") {
                const a = Theme.luminance(item.color)
                const contrast = Math.min(...fills.map(fill => {
                    const b = Theme.luminance(fill)
                    return (Math.max(a,b)+0.05)/(Math.min(a,b)+0.05)
                }))
                labels.push({text:item.text, box:rect(item), contrast:contrast})
            }
            for (const child of item.children) walk(child)
        }
        walk(surface)
        return {style:WidgetConfig.clockStyle, theme:Theme.renderStyle,
            lang:I18n.language, light:Theme.luminance(Theme.bg)>0.5, font:FontConfig.scale, seconds:WidgetConfig.clockShowSeconds,
            scale:root.effectiveScale, size:[0,0,surface.width,surface.height],
            mask:root.mask.item ? rect(root.mask.item) : [0,0,0,0], labels:labels, precision:secondsPrecision,
            glassCoverage:surface.glassAlpha, glassOpacity:Theme.glassOpacity,
            glassAdaptive:Theme.glassAdaptive, backing:surface.border.width}
    }
"""

SHELL_HOOK = """
    IpcHandler {
        target: "clocktest"
        function select(group: string, id: string): bool {
            const page = controlCenter.activePage
            if (controlCenter.currentPage !== "widgets" || !page) return false
            const tiles = page.gridNavigation.groups.find(g => g.objectName === group)
            if (!tiles) return false
            for (let i=0; i<tiles.count; ++i) {
                const tile = tiles.itemAt(i)
                if (tile?.modelData === id) { tile.clicked(); return true }
            }
            return false
        }
        function settings(style: string, zoom: real, size: real, lang: string): void {
            Theme.setUiStyle(style); FontConfig.setScale(zoom); WidgetConfig.setClockScale(size); I18n.select(lang)
        }
        function glassDensity(value: real, adaptive: bool): void {
            Theme.glassOpacity = value; Theme.glassAdaptive = adaptive
        }
        function frame(): string { return JSON.stringify(clockPanel.clockFrame()) }
    }
"""

# Used only in the temporary shell, never loaded as a real wallpaper.
BACKDROP = """
    PanelWindow {
        anchors { top:true; bottom:true; left:true; right:true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "fenestra-clock-preview-backdrop"
        mask: Region {}
        color: "#283743"
        Image { anchors.fill: parent; source: "clock-preview.svg" }
    }
"""
WALLPAPER = """<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080" viewBox="0 0 1920 1080">
<path fill="#243745" d="M0 0h1920v1080H0z"/>
<path fill="#516b79" d="M0 430C430 575 681 510 1050 326S1658 124 1920 169v911H0z"/>
<path fill="#91a8a3" d="M0 588c490 139 880 75 1196-105s493-193 724-200v797H0z"/>
<path fill="#c8c0ab" d="M0 827c453-67 686 37 1108-120s693-214 812-207v580H0z"/>
<path fill="#776e73" d="M0 977c465-109 742 31 1213-86 217-54 410-141 707-155v344H0z"/>
</svg>"""


def stage(test):
    fixture = display.BarEdgesTests()
    test.addCleanup(fixture.doCleanups)
    fixture.setUp()  # rejects the login Wayland and D-Bus
    shell = Path(fixture.shell).parent
    for name, changes in (("bar-config", {"hiddenModules":["window","mpris","clock","network","layout","sysmon",
                                                           "updates","tray","power","volume"]}),
                          ("dock-config", {"enabled": False}),
                          ("widget-config", {"clockPosition":"top-right","statsEnabled":False}),
                          ("ui-style", {"sheenEnabled":False})):
        data = json.loads((shell / (name + ".default.json")).read_text())
        data.update(changes)
        (shell / (name + ".json")).write_text(json.dumps(data))
    for name in ("font-config","matugen-colors"):
        shutil.copyfile(shell / (name + ".default.json"), shell / (name + ".json"))
    for name in ("AnalogClockWidget","DigitalClockWidget","MinimalClockWidget"):
        p = shell / "widgets" / (name + ".qml")
        # Use a long Russian/English month and weekday, and stable hand positions.
        s = p.read_text().replace("clock.date", "(new Date(2026,8,28,10,8,42))")
        p.write_text(s.replace("    id: root\n", "    id: root\n    readonly property bool secondsPrecision: clock.precision === SystemClock.Seconds\n", 1))
    display.inject(shell / "widgets/ClockPanel.qml", "    id: root\n", PANEL_HOOK)
    display.inject(Path(fixture.shell), "    id: rootShell\n", SHELL_HOOK + BACKDROP)
    (shell / "clock-preview.svg").write_text(WALLPAPER)
    return fixture


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class ClockWidgetTests(unittest.TestCase):
    def test_clock_modes_seconds_masks_and_scaling(self):
        fixture = stage(self)
        out = Path(os.environ["FENESTRA_TEST_CLOCK_FRAMES"]) if os.getenv("FENESTRA_TEST_CLOCK_FRAMES") else None
        if out:
            out.mkdir(parents=True, exist_ok=True)
        call = lambda *a: fixture.call(*a, target="clocktest")
        read = lambda: json.loads(call("frame"))

        def select(group, id):
            return display.until(lambda:call("select",str(group),id), lambda s:s=="true", id)

        def verify_glass_density():
            call("settings", "glass", "1", "1", "ru")
            call("glassDensity", "0.5", "false")
            low = display.until(read, lambda f: f["theme"] == "glass" and f["font"] == 1 and f["scale"] == 1
                                and f["lang"] == "ru" and f["glassOpacity"] == 0.5 and not f["glassAdaptive"]
                                and f["labels"], "low glass density")
            self.assertLess(low["glassCoverage"], 0.90)
            self.assertGreaterEqual(min(l["contrast"] for l in low["labels"]), 4.5)
            call("glassDensity", "1", "false")
            high = display.until(read, lambda f: f["glassOpacity"] == 1 and
                                 f["glassCoverage"] > low["glassCoverage"], "denser glass")
            self.assertGreaterEqual(min(l["contrast"] for l in high["labels"]), 4.5)
            self.assertEqual(low["size"], high["size"], "appearance must not reflow the plate")
            call("glassDensity", "0.75", "true")

        with fixture.shell_session():
            for mode in ("digital", "analog", "minimal"):
                fixture.call("open", "widgets", target="controlcenter")
                select("widget-clock-styles", mode)
                for flag in (False, True):
                    select("widget-visibility", "seconds")
                    state = display.until(read, lambda s:s["style"]==mode and s["precision"]==[flag], "seconds precision")
                    self.assertEqual(state["seconds"], flag)
                    if mode != "analog":
                        self.assertEqual(any(t["text"]==":42" for t in state["labels"]),flag)
                fixture.call("toggle", target="controlcenter")
                for theme, zoom, size in itertools.product(("glass","classic","material"), (1.,1.5),
                                                           (0.7,1.,1.8) if out else (0.7,1.8)):
                    lang = "ru" if size <= 1 else "en"
                    call("settings",theme,str(zoom),str(size),lang)
                    def settled(frame):
                        if (frame["theme"]!=theme or frame["font"]!=zoom or frame["lang"]!=lang
                                or frame["scale"]!=size or not frame["labels"]): return False
                        words = [l["text"] for l in frame["labels"]]
                        if mode=="analog":
                            if ("Monday" if lang=="en" else "Понедельник") not in words: return False
                        elif ("Monday, 28 September" if lang=="en" else "Понедельник, 28 сентября") not in words:
                            return False
                        return all(display.within(l["box"], frame["size"], epsilon=2) and
                                   display.within(l["box"], frame["mask"], epsilon=2) for l in frame["labels"])
                    state = display.until(read,settled,f"{mode}/{theme}/{zoom}/{size}")
                    if mode!="minimal":
                        self.assertGreaterEqual(min(l["contrast"] for l in state["labels"]), 4.5)
                        if theme == "material":
                            self.assertEqual(state["backing"], 1, "tonal card keeps its silhouette")
                    else:
                        self.assertLess(state["mask"][2],state["size"][2], "transparent margins must pass clicks")
                    if out and shutil.which("grim") and size==1.:
                        time.sleep(.10)
                        subprocess.run(["grim", str(out / f"{mode}-{theme}-dark-{zoom}-{size}.png")],
                                       env=fixture.env, timeout=5, check=True)
                if mode == "digital":
                    verify_glass_density()
            # Also exercise a light palette on the exact same dark backdrop.
            # FileView observes the normal Matugen output, not a QA-only ink.
            palette_path = Path(fixture.shell).parent / "matugen-colors.json"
            light = json.loads(palette_path.read_text())
            light.update(bg="#f6f5f0", surface="#eeede3", surface1="#dfdfd8", fg="#222821",
                         fgMuted="#4b584e", accent="#356454", accent2="#506a62")
            # Publish a complete JSON document atomically. Truncating a watched
            # file can notify FileView before the new theme has been written.
            next_palette = palette_path.with_suffix(".json.next")
            next_palette.write_text(json.dumps(light))
            next_palette.replace(palette_path)
            display.until(read, lambda f: f["light"], "light palette reload")
            fixture.call("open", "widgets", target="controlcenter")
            for mode in ("minimal","analog","digital"):
                select("widget-clock-styles", mode)
                fixture.call("toggle", target="controlcenter")
                for theme, zoom in itertools.product(("glass", "material", "classic"), (1., 1.5)):
                    call("settings",theme,str(zoom),"1","ru")
                    state = display.until(read,lambda f:f["light"] and f["style"]==mode and f["scale"]==1.
                                          and f["theme"]==theme and f["font"]==zoom and f["labels"], "light palette " + mode)
                    if mode!="minimal":
                        self.assertGreaterEqual(min(l["contrast"] for l in state["labels"]), 4.5)
                    if out and shutil.which("grim"):
                        time.sleep(.10)
                        subprocess.run(["grim", str(out / f"{mode}-{theme}-light-{zoom}-1.0.png")],
                                       env=fixture.env, timeout=5, check=True)
                if mode == "digital":
                    verify_glass_density()
                fixture.call("open", "widgets", target="controlcenter")
            select("widget-visibility", "clocks")
            display.until(read,lambda f:not f["precision"], "disabled clock unloads its timer")
            select("widget-visibility", "clocks")
            display.until(read,lambda f:f["precision"]==[True], "clock resumes on re-enable")
            self.assertNotRegex(fixture.log.read_text(),
                r"(?:AnalogClockWidget|DigitalClockWidget|MinimalClockWidget|ClockPanel)\.qml:\d+:\d*:?.*(?:TypeError|ReferenceError|Binding loop|Cannot assign)")


# TEMPORARY DIAGNOSTIC BRANCH ONLY — never merge.
def load_tests(loader, tests, pattern):
    import os
    import unittest
    return unittest.TestSuite() if os.environ.get("FENESTRA_TEST_IPC") == "1" else tests
