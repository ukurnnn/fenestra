"""Exercise the actual page, shelf helper, draft, grid activation and widget disk state."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires an isolated Wayland/qs session")
class StudiosIpcTests(unittest.TestCase):
    def test_shelf_preview_cancel_apply_and_widget_keyboard(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            shell = shutil.copytree(SHELL, home / ".config" / "quickshell")
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(home / ".config"),
                       XDG_DATA_HOME=str(home / "data"), XDG_STATE_HOME=str(home / "state"),
                       XDG_CACHE_HOME=str(home / "cache"), FENESTRA_NIRI_GLASS="0",
                       FENESTRA_NO_SHELL_UPDATE_CHECK="1")
            for k in ("QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"):
                env.pop(k, None)
            (shell / "shell.qml").write_text('''
import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "widgets/WidgetGeometry.js" as Geometry
import "widgets" as Widgets
import "controlcenter" as Settings
ShellRoot {
    id: harness
    ControlCenter { id: cc }
    Widgets.ClockPanel { id: clockPanel }
    Widgets.StatsPanel { id: statsPanel }
    function activate(n) { cc.navZone = "content"; cc.contentFocusIndex = n; cc.activateFocused() }
    IpcHandler {
        id: api
        target: "studiotest"
        function open(page: string): void { cc.openPage(page) }
        function click(n: int): void { harness.activate(n) }
        function clickControl(id: string): bool {
            const nav = cc.gridNavigation
            for (let i=0; nav && i<nav.count; ++i) {
                if (nav.itemAt(i)?.objectName === id) { harness.activate(i); return true }
            }
            return false
        }
        function widgetNavigation(): bool {
            const page = cc.activePage, nav = page?.gridNavigation
            if (cc.currentPage !== "widgets" || !nav) return false
            let arrange = false, size = 0, grid = 0
            for (let i=0; i<nav.count; ++i) {
                const item = nav.itemAt(i)
                if (!item || item instanceof Settings.CCCornerTile) return false
                if (item.objectName === "widget-placement") arrange = true
                if (item.objectName.startsWith("widget-clock-size-")
                        || item.objectName.startsWith("widget-stats-size-")) size++
                if (item.objectName.startsWith("widget-grid-")) grid++
            }
            return arrange && size === 6 && grid === 7
        }
        function scrollToLastSetting(): void {
            const p = cc.activePage
            if (cc.currentPage === "studio") {
                const view = p.gridNavigation.viewport
                view.contentY = Math.max(0, view.contentHeight - view.height)
            }
        }
        function showShelf(): void { harness.activate(cc.gridNavigation.count - 3) }
        function save(name: string): void { const d = cc.activePage.recipes; d.run("save", [name, JSON.stringify(d.recipe())]) }
        function load(path: string): void { cc.activePage.recipes.run("import", [path]) }
        function read(name: string): void { cc.activePage.recipes.run("load", [name]) }
        function stage(): void { cc.stageStudioPreview({style:"glass", font:"Hack Nerd Font", fontScale:1.3, presetId:"nord"}) }
        function state(): string {
            const p = cc.activePage
            const d = cc.currentPage === "studio" ? p?.recipes : null
            const studio = cc.currentPage === "studio" && p
            const action = studio ? p.actions[2] : null
            return JSON.stringify({ route: cc.currentPage, loaded: !!p,
                savedLook: studio ? p.savedLook : "", previewLook: studio ? p.previewLook : "",
                composing: studio ? p.composing : false, names: studio ? (p.recipes?.names ?? []) : [],
                inlineEntries: studio ? (p.recipes?.entries ?? []) : [],
                scroll: studio ? p.gridNavigation.viewport.contentY : 0,
                // Both points are in the page loader's space: the entire toolbar is
                // visible and outside the scroll viewport even at the last setting.
                actionTop: action ? Math.round(action.mapToItem(p.parent, 0, 0).y) : 0,
                actionBottom: action ? Math.round(action.mapToItem(p.parent, 0, action.height).y) : 0,
                viewportBottom: studio ? Math.round(p.gridNavigation.viewport.mapToItem(p.parent, 0, p.gridNavigation.viewport.height).y) : 0,
                pageBottom: studio ? Math.round(p.parent.height) : 0, count: cc.gridNavigation?.count ?? 0,
                folder: d?.folder ?? "", busy: d?.busy ?? false, shelf: d?.opened ?? false, message: d?.message ?? "", error: d?.error ?? false,
                dirty: Theme.studioDraft !== null, style:Theme.renderStyle, font:FontConfig.family, scale:FontConfig.scale,
                centerVisible:cc.visible, editing:WidgetConfig.editMode, clock:WidgetConfig.clockScale, stats:WidgetConfig.statsScale })
        }
        function panelCheck(): bool {
            for (const p of [clockPanel, statsPanel]) {
                if (p.surfaceWidth <= 0 || p.surfaceHeight <= 0 || p.effectiveScale <= 0) return false
                if (p.resolveX() + p.surfaceWidth > p.width - p.rightReserve + 1
                    || p.resolveY() + p.surfaceHeight > p.height - p.bottomReserve + 1
                    || p.resolveX() < p.leftReserve || p.resolveY() < p.topReserve) return false
            }
            return true
        }
        function resizeClock(): void { clockPanel.beginResize("br", 100, 100); clockPanel.moveResize(125, 125); clockPanel.endResize() }
        function dragClock(): void { clockPanel.beginDrag(100, 100); clockPanel.moveDrag(-5000, 5000); clockPanel.endDrag() }
        function geometry(): bool {
            for (const w of [0,1,16,220,1920]) for (const h of [0,1,120,1080]) {
                for (const b of ["top","bottom","left","right"]) for (const d of ["top","bottom","left","right",""]) {
                    const r = Geometry.insets(w,h,b,102,d,88)
                    const f = Geometry.fit(w,h,364,194,r)
                    if (!isFinite(f) || f < 0 || f*364+r.left+r.right > w+0.001 || f*194+r.top+r.bottom > h+0.001) return false
                    if (w === 1920 && h === 1080 && r[b] !== 110 + (b === d ? 88 : 0)) return false
                }
            }
            return true
        }
    }
}
''')
            ui = json.loads((shell / "ui-style.default.json").read_text())
            ui.update(uiStyle="classic", sheenEnabled=False)
            (shell / "ui-style.json").write_text(json.dumps(ui))
            (shell / "color-presets.json").write_text(json.dumps({"active":"stone-trio", "colorMode":"dark", "wallpaperMode":"dark"}))
            for n in ("matugen-colors", "font-config", "widget-config"):
                shutil.copyfile(shell / (n + ".default.json"), shell / (n + ".json"))
            watch = [shell / (n + ".json") for n in ("matugen-colors", "font-config", "ui-style", "color-presets", "widget-config")]
            snapshot = lambda: [f.read_bytes() for f in watch]
            origin = snapshot()
            qs = shutil.which("qs")
            path = home / "test.log"
            def call(*args, check=True):
                out = subprocess.run([qs, "ipc", "call", "studiotest", *args], env=env, cwd=home, stdout=subprocess.PIPE,
                                     stderr=subprocess.PIPE, text=True, timeout=5)
                if check:
                    self.assertEqual(out.returncode, 0, out.stderr + out.stdout + path.read_text()[-4000:])
                return out.stdout.strip()
            def wait(**expect):
                state = {}
                deadline = time.monotonic() + 8
                while process.poll() is None and time.monotonic() < deadline:
                    raw = call("state", check=False)
                    if raw.startswith("{"):
                        state = json.loads(raw)
                        if all((v(state.get(k)) if callable(v) else state.get(k) == v) for k,v in expect.items()):
                            return state
                    time.sleep(.075)
                self.fail(f"Expected {expect} got {state}\n{path.read_text()[-6000:]}")
            with path.open("w") as log:
                process = subprocess.Popen([qs], env=env, cwd=home, stdout=log, stderr=log)
                try:
                    wait(loaded=True)
                    self.assertEqual(call("geometry"), "true")  # 400 viewport/edge combinations
                    call("open", "studio")
                    clean = wait(route="studio", loaded=True, style="classic", count=4, composing=False, busy=False, folder=bool)
                    self.assertEqual(clean["savedLook"], clean["previewLook"])
                    # The normal entry is a compact shelf, not a second Colors/Fonts page.
                    self.assertEqual(call("clickControl", "theme-compose"), "true")
                    wait(composing=True, count=lambda c: c >= 20)
                    for value in ("Stone Trio", "JetBrains Mono", "100%"):
                        self.assertIn(value, clean["savedLook"])
                    self.assertGreaterEqual(clean["actionTop"], clean["viewportBottom"])
                    self.assertLessEqual(clean["actionBottom"], clean["pageBottom"] + 1)
                    self.assertGreater(clean["actionBottom"], clean["actionTop"])
                    call("scrollToLastSetting")
                    scrolled = wait(scroll=lambda y: y > 0)
                    self.assertEqual(scrolled["actionTop"], clean["actionTop"])
                    call("stage")
                    draft = wait(dirty=True, style="glass", font="Hack Nerd Font", scale=1.3)
                    self.assertEqual(draft["savedLook"], clean["savedLook"])
                    for value in ("Nord", "Hack", "130%"):
                        self.assertIn(value, draft["previewLook"])
                    self.assertLessEqual(draft["actionBottom"], draft["pageBottom"] + 1)
                    call("showShelf")
                    wait(shelf=True, busy=False, folder=bool)
                    call("save", "День")
                    wait(message=lambda m: m and ".fenestra-look.json" in m)
                    saved = home / "data/fenestra/studio/День.fenestra-look.json"
                    self.assertEqual(json.loads(saved.read_text())["palette"], "nord")
                    self.assertEqual(snapshot(), origin)
                    call("open", "widgets")
                    wait(route="widgets", loaded=True, dirty=False)
                    call("open", "studio")
                    wait(route="studio", composing=False, names=["День"], count=5)
                    call("showShelf")
                    wait(shelf=True, busy=False, folder=bool)
                    foreign = home / "outside.json"
                    foreign.write_text('{"kind":"not a look"}')
                    call("load", str(foreign))
                    wait(error=True, dirty=False)
                    shutil.copyfile(saved, foreign)
                    call("load", str(foreign))
                    state = wait(shelf=False, dirty=True, style="glass")
                    self.assertEqual(snapshot(), origin)
                    call("click", str(state["count"]-2))  # Cancel
                    wait(dirty=False, style="classic")
                    self.assertEqual(snapshot(), origin)
                    # A saved look card is available directly on the page, with its
                    # validated metadata. Choosing it previews but must not write.
                    saved_state = wait(names=["День"], inlineEntries=lambda es: len(es)==1)
                    self.assertEqual(saved_state["inlineEntries"][0]["preset"]["palette"], "nord")
                    self.assertEqual(call("clickControl", "saved-theme-День"), "true")
                    state = wait(shelf=False, dirty=True)
                    self.assertEqual(snapshot(), origin)
                    call("click", str(state["count"]-1))  # Apply
                    committed = wait(dirty=False, style="glass", scale=1.3)
                    self.assertEqual(committed["savedLook"], draft["previewLook"])
                    self.assertEqual(committed["previewLook"], committed["savedLook"])
                    # The UI commits immediately after the palette save; its separate
                    # atomic font/preset writes may finish on the next event-loop turn.
                    deadline = time.monotonic() + 8
                    while time.monotonic() < deadline:
                        if (json.loads(watch[1].read_text())["family"] == "Hack Nerd Font"
                                and json.loads(watch[3].read_text())["active"] == "nord"):
                            break
                        time.sleep(.075)
                    self.assertEqual(json.loads(watch[1].read_text())["family"], "Hack Nerd Font")
                    self.assertEqual(json.loads(watch[3].read_text())["active"], "nord")
                    call("open", "widgets")
                    wait(route="widgets", loaded=True, clock=1, stats=1)
                    self.assertEqual(call("widgetNavigation"), "true")
                    self.assertEqual(watch[4].read_bytes(), origin[4])
                    self.assertEqual(call("clickControl", "widget-placement"), "true")
                    wait(editing=True, centerVisible=False)  # Arrange hands pointer input to the desktop.
                    call("open", "widgets")
                    wait(editing=True, centerVisible=True)
                    self.assertEqual(call("clickControl", "widget-clock-size-increase"), "true")  # clock +5%; leaves stats alone
                    wait(clock=1.05, stats=1)
                    self.assertEqual(call("clickControl", "widget-stats-size-decrease"), "true")  # stats -5%
                    wait(clock=1.05, stats=.95)
                    self.assertEqual(json.loads(watch[4].read_text())["statsScale"], .95)
                    self.assertEqual(call("clickControl", "widget-clock-size-reset"), "true")  # reset clock only
                    wait(clock=1, stats=.95)
                    self.assertFalse(json.loads(watch[4].read_text()).get("editMode"))
                    self.assertEqual(call("panelCheck"), "true")
                    call("resizeClock")
                    wait(clock=lambda s: s > 1, stats=.95)
                    call("dragClock")
                    self.assertEqual(call("panelCheck"), "true")
                    self.assertEqual(json.loads(watch[4].read_text())["clockPosition"], "custom")
                    self.assertEqual(call("clickControl", "widget-placement"), "true")  # Done locks widgets without dismissing the center.
                    wait(editing=False, centerVisible=True)
                    self.assertNotRegex(path.read_text(), r"(?:StudioPresetDialog|CCThemeStudioPage|CCWidgetsPage|WidgetConfig)\.qml:\d+: (?:TypeError|ReferenceError|Binding loop|Cannot assign)")
                finally:
                    process.terminate()
                    process.wait(timeout=5)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
