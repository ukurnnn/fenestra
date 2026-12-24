"""Exercise the actual panel and dock on a disposable layer-shell display.

Run with FENESTRA_TEST_IPC=1, a private Wayland compositor and session bus.
The only instrumentation is in a temporary copy of the real shell.
"""
import contextlib
import itertools
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

from qml_fixture import niri_fixture


SHELL = Path(__file__).resolve().parents[1] / "shell"
EDGES = ("top", "bottom", "left", "right")
OPPOSITE = {"top": "bottom", "bottom": "top", "left": "right", "right": "left"}
HOOK = """
    signal qaClickArrow(int direction)
    IpcHandler {
        target: "testbar"
        function pageReady(id: string): bool {
            const page = controlCenter.activePage
            return controlCenter.currentPage === id && !!page && page.width > 0 && page.height > 0
                && page.contentHeight > 0 && page.gridNavigation.count > 0
        }
        function clickEdgeTile(edge: string): bool {
            const grid = controlCenter.activePage?.gridNavigation?.groups.find(group => group?.objectName === "bar-position-grid")
            if (!grid) return false
            for (let i=0; i<grid.count; i++) {
                const tile = grid.itemAt(i)
                if (tile?.modelData.id === edge) { tile.clicked(); return true }
            }
            return false
        }
        function arrow(direction: int): void { rootShell.qaClickArrow(direction) }
        function rapidEdges(): void {
            for (let i=0; i<10; i++) {
                for (const edge of ["bottom", "top", "right", "left"]) BarConfig.setPosition(edge)
            }
        }
        function crowded(): void {
            // Legitimate source data, without forcing a geometry or layout result.
            const count = Math.max(12, Math.floor((mainPanel.screen.width - 96) / 32))
            NiriService.allWorkspaces = Array.from({length: count}, (_, i) =>
                ({ id: i+1, idx: i+1, output: mainPanel.screen.name, is_active: i === 0 }))
        }
        function configure(edge: string, scale: real): void {
            Theme.sheenEnabled = false
            FontConfig.setScale(scale)
            BarConfig.setPosition(edge)
        }
        function setDock(edge: string): void {
            DockConfig.position = edge
            DockConfig.enabled = true
            dock.revealed = true
            dock.cancelHide()
        }
        function hideModule(id: string, hidden: bool): void { BarConfig.setModuleHidden(id, hidden) }
        function state(): string {
            const modules = {}, originals = {}, rail = sideRailLoader.item
            for (const id of Object.keys(mainPanel.moduleItems)) {
                const original = mainPanel.moduleItems[id]
                originals[id] = original.visible
                const item = rail ? rail.itemFor(id) : original
                if (!item || !item.visible || item.width <= 0 || item.height <= 0) continue
                const r = mainPanel.itemRect(item)
                modules[id] = [r.x, r.y, r.width, r.height]
            }
            const v = mainPanel.itemRect(overflowFlick)
            return JSON.stringify({
                overflow: mainPanel.horizontalOverflow,
                viewport: [v.x, v.y, v.width, v.height], clip: overflowFlick.clip,
                scroll: overflowFlick.contentX, maxScroll: overflowFlick.contentWidth - overflowFlick.width,
                edge: BarConfig.position, scale: FontConfig.scale, vertical: BarConfig.vertical,
                screen: [mainPanel.screen.width, mainPanel.screen.height],
                panel: [mainPanel.width, mainPanel.height], shown: mainPanel.visible,
                anchors: [mainPanel.anchors.top, mainPanel.anchors.bottom,
                          mainPanel.anchors.left, mainPanel.anchors.right],
                zone: mainPanel.exclusiveZone, rail: !!rail, originals: originals, modules: modules,
                dock: dock.qaGeometry()
            })
        }
    }
"""
ARROW_HOOK = """
                    Connections {
                        target: rootShell
                        function onQaClickArrow(direction) {
                            if (arrowHover.parent.modelData === direction) arrowHover.clicked(null)
                        }
                    }
"""
DOCK_HOOK = """
    function qaGeometry() {
        const rect = item => {
            const r = root.itemRect(item)
            return [r.x, r.y, r.width, r.height]
        }
        return { edge: normalizedEdge, visible: visible, revealed: revealed, zone: exclusiveZone,
                 size: [width, height], strip: rect(stripMouse), surface: rect(dockSurface) }
    }
"""


def inject(path, marker, hook):
    source = path.read_text()
    if source.count(marker) != 1:
        raise AssertionError(f"Cannot locate unique hook point in {path.name}")
    path.write_text(source.replace(marker, marker + hook))


def within(inner, outer, epsilon=1):
    x, y, w, h = inner
    ox, oy, ow, oh = outer
    return (w > 0 and h > 0 and x >= ox-epsilon and y >= oy-epsilon
            and x+w <= ox+ow+epsilon and y+h <= oy+oh+epsilon)


def overlaps(a, b, epsilon=1):
    x, y, w, h = a
    xx, yy, ww, hh = b
    return min(x+w, xx+ww)-max(x, xx) > epsilon and min(y+h, yy+hh)-max(y, yy) > epsilon


def until(read, matches, label, timeout=6):
    deadline = time.monotonic() + timeout
    current = None
    while time.monotonic() < deadline:
        current = read()
        if matches(current):
            return current
        time.sleep(0.06)
    raise AssertionError(f"{label}: last result: {current!r}")


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class BarEdgesTests(unittest.TestCase):
    def setUp(self):
        # The production shell registers a notification server. Never start the
        # fixture on an ordinary login's socket or session bus, even by mistake.
        runtime = Path(os.environ.get("XDG_RUNTIME_DIR", "")).resolve()
        login = Path(f"/run/user/{os.getuid()}")
        display = Path(os.environ.get("WAYLAND_DISPLAY", "wayland-0"))
        bus = os.environ.get("DBUS_SESSION_BUS_ADDRESS", "")
        if (runtime == login or (runtime / display).resolve().parent != runtime
                or not bus or f"{login}/bus" in bus):
            self.skipTest("an isolated XDG_RUNTIME_DIR, Wayland display and session bus are required")
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        home = Path(tmp.name)
        shell = shutil.copytree(SHELL, home / ".config/quickshell")
        self.config = shell / "bar-config.json"
        # Deterministic initial file; no races with default-file migration.
        self.config.write_bytes((shell / "bar-config.default.json").read_bytes())
        (shell / "dock-config.json").write_bytes((shell / "dock-config.default.json").read_bytes())
        inject(shell / "shell.qml", "    id: rootShell\n", HOOK)
        inject(shell / "shell.qml", "                    id: arrowHover\n", ARROW_HOOK)
        inject(shell / "Dock.qml", "    id: root\n", DOCK_HOOK)
        stubs = home / "bin"
        stubs.mkdir()
        for name in ("checkupdates", "pacman", "cliphist", "curl", "nmcli", "bluetoothctl",
                     "powerprofilesctl", "wpctl", "pactl", "playerctl"):
            (stubs / name).symlink_to("/bin/false")
        self.env = dict(os.environ, HOME=tmp.name, XDG_CONFIG_HOME=str(home / ".config"),
                        XDG_STATE_HOME=str(home / ".state"), XDG_CACHE_HOME=str(home / ".cache"),
                        XDG_DATA_HOME=str(home / ".local/share"), PATH=f"{stubs}:{os.environ['PATH']}",
                        NO_COLOR="1", FENESTRA_NO_SHELL_UPDATE_CHECK="1",
                        # A failing fixture must not leave an interactive crash dialog
                        # over subsequent tests on the shared headless display.
                        QS_DISABLE_CRASH_HANDLER="1",
                        DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/no-system-bus")
        for key in ("QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"):
            self.env.pop(key, None)
        self.shell = str(shell / "shell.qml")
        self.log = home / "shell.log"

    def call(self, *args, check=True, target="testbar"):
        result = subprocess.run(["qs", "ipc", "-p", self.shell, "call", target, *args],
                                env=self.env, capture_output=True, text=True, timeout=4)
        if check:
            self.assertEqual(result.returncode, 0, (args, result.stderr, result.stdout))
        return result.stdout.strip()

    def state(self):
        return json.loads(self.call("state"))

    @contextlib.contextmanager
    def shell_session(self):
        with self.log.open("w") as stream:
            proc = subprocess.Popen(["qs", "-p", self.shell], env=self.env, stdout=stream, stderr=stream)
            try:
                def startup():
                    if proc.poll() is not None:
                        self.fail(self.log.read_text()[-3500:])
                    return self.call("state", check=False)
                until(startup, lambda s: s.startswith("{"), "QML startup", timeout=12)
                yield
            finally:
                proc.terminate()
                try:
                    proc.wait(4)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()

    def assert_settled(self, check, *args):
        # A layer configure and Qt Quick Row's layout polish complete asynchronously.
        # Test the presented layout, not the setter's half-applied scene.
        deadline = time.monotonic() + 2.5
        while True:
            state = self.state()
            try:
                check(state, *args)
                return state
            except AssertionError:
                if time.monotonic() >= deadline:
                    raise
            time.sleep(0.06)

    def assert_panel(self, state, edge, scale):
        screen_w, screen_h = state["screen"]
        w, h = state["panel"]
        vertical = edge in ("left", "right")
        self.assertTrue(state["shown"])
        self.assertEqual(state["edge"], edge)
        self.assertEqual(state["scale"], scale)
        self.assertEqual(state["vertical"], vertical)
        self.assertEqual(state["rail"], vertical)
        self.assertEqual(state["anchors"], [side != OPPOSITE[edge] for side in EDGES])
        self.assertEqual(state["panel"], [round(68*scale), screen_h] if vertical else [screen_w, 52])
        self.assertEqual(state["zone"], w if vertical else 48)
        if vertical:
            self.assertFalse(any(state["originals"].values()), "horizontal items must not double-paint")
        modules = state["modules"]
        essential = {"workspaces", "window", "clock", "volume", "power", "network", "layout", "sysmon"}
        self.assertTrue(essential <= set(modules), (edge, scale, modules))
        for name, rect in modules.items():
            # A tall rail may be scrollable; its primary axis is then its content, not the viewport.
            if vertical:
                self.assertGreaterEqual(rect[0], -1, name)
                self.assertLessEqual(rect[0] + rect[2], w+1, name)
            elif state["overflow"]:
                self.assertGreaterEqual(rect[1], -1, name)
                self.assertLessEqual(rect[1]+rect[3], h+1, name)
            else:
                self.assertTrue(within(rect, [0, 0, w, h]), (edge, name, rect, w, h))
        if state["overflow"]:
            self.assertTrue(state["clip"])
            self.assertTrue(within(state["viewport"], [0, 0, w, h]))
        for (one, a), (two, b) in itertools.combinations(modules.items(), 2):
            self.assertFalse(overlaps(a, b), (edge, scale, one, a, two, b))

    def assert_dock(self, state, edge, dock_edge):
        w, h = state["screen"]
        pw, ph = state["panel"]
        dock = state["dock"]
        dw, dh = dock["size"]
        self.assertEqual(dock["edge"], dock_edge)
        self.assertTrue(dock["visible"] and dock["revealed"])
        self.assertLessEqual(dock["zone"], 0, "the auto-hiding dock must not reserve space")
        # A normal layer surface may already be inset by the compositor's exclusive zone.
        # A full-output dock instead supplies its own inset. Translate local geometry once.
        dx = w-dw if edge == "left" else 0
        dy = h-dh if edge == "top" else 0
        panel = [w-pw if edge == "right" else 0, h-ph if edge == "bottom" else 0, pw, ph]
        for name in ("strip", "surface"):
            x, y, rw, rh = dock[name]
            screen_rect = [dx+x, dy+y, rw, rh]
            self.assertTrue(within(screen_rect, [0, 0, w, h]), (name, screen_rect, w, h))
            self.assertFalse(overlaps(screen_rect, panel), (edge, dock_edge, name, screen_rect, panel))
            if name == "strip" and edge == dock_edge:
                sx, sy, sw, sh = screen_rect
                margin = {"left": sx-pw, "right": w-pw-sx-sw,
                          "top": sy-ph, "bottom": h-ph-sy-sh}[edge]
                self.assertAlmostEqual(margin, 0, delta=1,
                                       msg=f"{edge}: hover strip has a {margin}px dead zone")

    def use_fixture_stream(self):
        niri_fixture(self.env, self.env["HOME"])

    def test_four_edges_scale_dock_and_persistence(self):
        self.use_fixture_stream()
        with self.shell_session():
            for scale, edge in itertools.product((1, 1.5), EDGES):
                with self.subTest(edge=edge, scale=scale):
                    self.call("configure", edge, str(scale))
                    vertical = edge in ("left", "right")
                    until(self.state, lambda s: s["edge"] == edge and s["scale"] == scale
                          and (s["panel"][0] == round(68*scale) if vertical else s["panel"][1] == 52)
                          and s["rail"] == vertical, "panel surface configure")
                    with self.subTest(component="module layout"):
                        self.assert_settled(self.assert_panel, edge, scale)
                    until(lambda: json.loads(self.config.read_text() or "{}"),
                          lambda cfg: cfg.get("position") == edge, "saved edge")
                    for dock_edge in EDGES:
                        self.call("setDock", dock_edge)
                        until(self.state, lambda s: s["dock"]["edge"] == dock_edge
                                      and s["dock"]["revealed"] and min(s["dock"]["size"]) > 0,
                                      "dock surface configure")
                        with self.subTest(dock=dock_edge):
                            self.assert_settled(self.assert_dock, edge, dock_edge)
            # Force and operate the overflow even on a spacious CI display.
            self.call("configure", "top", "1.5")
            self.call("crowded")
            until(self.state, lambda s: s["overflow"] and s["maxScroll"] > 1, "overflow")
            self.assert_settled(self.assert_panel, "top", 1.5)
            for direction, which in ((1, "volume"), (-1, "workspaces")):
                for _ in range(12):
                    self.call("arrow", str(direction))
                    moved = self.state()
                    if abs(moved["scroll"] - (moved["maxScroll"] if direction == 1 else 0)) <= 1:
                        break
                self.assertAlmostEqual(moved["scroll"], moved["maxScroll"] if direction == 1 else 0, delta=1)
                self.assertTrue(within(moved["modules"][which], moved["viewport"]), (direction, which, moved))
            self.call("configure", "right", "1.5")
            # Wait for the accepted edge to reach disk before writing other settings.
            until(lambda: json.loads(self.config.read_text() or "{}"), lambda c: c.get("position") == "right", "edge saved")
            self.call("hideModule", "volume", "true")
            until(self.state, lambda s: "volume" not in s["modules"], "hidden rail item")
            self.call("hideModule", "volume", "false")
            until(self.state, lambda s: "volume" in s["modules"], "restored rail item")
            self.call("rapidEdges")
            self.call("configure", "invalid", "1.5")
            self.assertEqual(self.state()["edge"], "left", "invalid edge should not replace a valid edge")
            until(lambda: json.loads(self.config.read_text() or "{}"), lambda cfg:
                  cfg.get("position") == "left" and "volume" not in cfg.get("hiddenModules", []),
                  "saved final config")
        with self.shell_session():
            until(self.state, lambda s: s["edge"] == "left" and s["rail"]
                             and s["scale"] == 1.5 and s["panel"][0] == 102, "reload")
            self.assert_settled(self.assert_panel, "left", 1.5)

    def test_control_center_loads_and_activates_edge_tiles(self):
        with self.shell_session():
            for page in ("layoutstudio", "bar"):
                self.call("open", page, target="controlcenter")
                until(lambda: self.call("pageReady", page), lambda r: r == "true", page + " QML content")
            for edge in ("right", "bottom", "left", "top"):
                self.assertEqual(self.call("clickEdgeTile", edge), "true", edge)
                until(lambda: json.loads(self.config.read_text() or "{}"),
                      lambda c: c.get("position") == edge, "saved tile selection")
                self.assert_settled(self.assert_panel, edge, 1)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
