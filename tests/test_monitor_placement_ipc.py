"""Exercise real output assignment, mixed scale, unplug/return and persistence.

Starts its OWN two-output headless compositor, D-Bus and Fenestra; it never
changes the test runner's outputs, including if run from an actual desktop.
"""
import contextlib
from collections import Counter
import re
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
A, B = "HEADLESS-1", "HEADLESS-2"
BAR_MARK, DOCK_MARK = bytes.fromhex("b00b7f"), bytes.fromhex("19ed53")
POPUP_MARK = bytes.fromhex("b118b6")
# Software compositing can quantize opaque card pixels by a single channel
# codepoint, even before grim rescales fractional outputs (e.g. #b018b5).
# Match only aligned RGB pixels within exactly ±1 of the test marker.
POPUP_MARK_PATTERN = re.compile(rb"[\xb0-\xb2][\x17-\x19][\xb5-\xb7]")


def popup_marker_count(raw):
    match = re.match(rb"P6\s+(\d+)\s+(\d+)\s+255\n", raw)
    if not match:
        raise AssertionError(f"Invalid popup PPM header: {raw[:32]!r}")
    w, h = map(int, match.groups())
    pixels = raw[match.end():]
    if len(pixels) != w*h*3:
        raise AssertionError(f"Invalid popup PPM pixel count: {len(pixels)} != {w*h*3}")
    return sum(hit.start() % 3 == 0 for hit in POPUP_MARK_PATTERN.finditer(pixels))

HOOK = """
    function qaChooser(item) {
        if (!item) return null
        if (item.objectName === "monitorPlacementChooser") return item
        for (const child of item.children ?? []) {
            const match = qaChooser(child)
            if (match) return match
        }
        return null
    }
    IpcHandler {
        target: "monitorqa"
        function press(which: string, value: string): bool {
            const page = controlCenter.activePage, chooser = rootShell.qaChooser(page)
            if (!chooser) return false
            // Settings pages can insert/reorder controls independently of
            // this fixture. Identify the edge grid by its stable model ids,
            // not by its ordinal in the keyboard-navigation groups.
            const edges = ["top", "bottom", "left", "right"]
            const grid = which === "target" ? chooser.targets : which === "option" ? chooser.options
                : page.gridNavigation.groups.find(group => group?.model?.length === edges.length
                    && edges.every(edge => group.model.some(row => row?.id === edge)))
            if (!grid) return false
            for (let i=0; i<grid.count; ++i) {
                const t = grid.itemAt(i)
                if (t && (which === "edge" ? t.modelData?.id : t.modelData) === value) {
                    t.clicked()
                    return true
                }
            }
            return false
        }
        function dockSize(n: int): void { DockConfig.setIconSize(n) }
        function openFromDock(): void { dock.launcherRequested() }
        function calendar(): void { calendarPopup.toggleFromBar() }
        function calendarState(): string {
            return JSON.stringify([calendarPopup.visible, calendarPopup.screen?.name ?? "", calendarPopup.invokedOutput,
                calendarPopup.WlrLayershell.keyboardFocus === WlrKeyboardFocus.OnDemand])
        }
        function overlayScreens(): string {
            return JSON.stringify([appLauncher.visible, appLauncher.screen?.name,
                                   calendarPopup.visible, calendarPopup.screen?.name])
        }
        function focusOn(name: string): void { NiriService.allWorkspaces = [{id:1,idx:1,is_active:true,is_focused:true,output:name}] }
        function reveal(): void { dock.revealed = true; dock.cancelHide() }
        function state(): string {
            const screens = Quickshell.screens.map(s => [s.name, s.width, s.height, s.devicePixelRatio])
            return JSON.stringify({ screens, bar: [mainPanel.screen?.name ?? "", BarConfig.effectivePosition,
                mainPanel.visible, mainPanel.width, mainPanel.height],
                dock: [dock.screen?.name ?? "", dock.normalizedEdge, dock.visible, dock.iconCellSize, dock.barReserve],
                edges: Quickshell.screens.map(s => [s.name, BarConfig.edgeOn(s), DockConfig.edgeOn(s)]),
                dockArea: [dock.width, dock.height],
                preferred: [BarConfig.placement.preferredOutput, DockConfig.placement.preferredOutput],
                fallback: [BarConfig.placement.onFallback, DockConfig.placement.onFallback] })
        }
    }
"""
# Test-only pixels inside the actual layer surfaces, sampled from each
# compositor output with grim. No mock ShellScreen or synthetic geometry.
BAR_PIX = '        Rectangle { z: 10000; x: 5; y: 5; width: 14; height: 14; color: "#b00b7f" }'
DOCK_PIX = '    Rectangle { z: 10000; anchors.centerIn: dockSurface; width: 14; height: 14; color: "#19ed53" }'


def inject(path, marker, extra):
    text = path.read_text()
    assert text.count(marker) == 1, marker
    path.write_text(text.replace(marker, marker + "\n" + extra + "\n"))


def wait(fn, predicate, label, timeout=9):
    end = time.monotonic() + timeout
    value = None
    while time.monotonic() < end:
        value = fn()
        if predicate(value):
            return value
        time.sleep(0.06)
    raise AssertionError(f"{label}: last result {value}")


def stop(p):
    p.terminate()
    try:
        p.wait(4)
    except subprocess.TimeoutExpired:
        p.kill()
        p.wait()


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1"
                     and all(shutil.which(x) for x in ("sway", "swaymsg", "qs", "grim", "dbus-daemon")),
                     "requires isolated layer-shell integration tools")
class MonitorPlacementTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        home = Path(tmp.name)
        runtime = home / "runtime"
        runtime.mkdir(mode=0o700)
        config = home / ".config"
        shell = shutil.copytree(SHELL, config / "quickshell")
        self.bar_json = shell / "bar-config.json"
        self.bar_json.write_bytes((shell / "bar-config.default.json").read_bytes())
        d = json.loads((shell / "dock-config.default.json").read_text())
        d["enabled"] = True
        (shell / "dock-config.json").write_text(json.dumps(d))
        self.shell = str(shell / "shell.qml")
        inject(shell / "shell.qml", "    id: rootShell\n", HOOK)
        inject(shell / "shell.qml", "        id: mainPanel\n", BAR_PIX)
        inject(shell / "Dock.qml", "    id: root\n", DOCK_PIX)
        stubs = home / "bin"
        stubs.mkdir()
        for name in ("niri", "curl", "wpctl", "pactl", "playerctl", "bluetoothctl", "nmcli",
                     "checkupdates", "pacman", "cliphist", "powerprofilesctl"):
            (stubs / name).symlink_to("/bin/false")
        self.env = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(config),
                        XDG_STATE_HOME=str(home / "state"), XDG_CACHE_HOME=str(home / "cache"),
                        XDG_DATA_HOME=str(home / "data"), XDG_RUNTIME_DIR=str(runtime),
                        WLR_BACKENDS="headless", WLR_RENDERER="pixman", WLR_LIBINPUT_NO_DEVICES="1",
                        WLR_HEADLESS_OUTPUTS="2", QT_QPA_PLATFORM="wayland", QT_QUICK_BACKEND="software",
                        DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/no-system-bus",
                        NO_COLOR="1", FENESTRA_NO_SHELL_UPDATE_CHECK="1",
                        PATH=f"{stubs}:{os.environ['PATH']}")
        for key in ("SWAYSOCK", "WAYLAND_DISPLAY", "DISPLAY", "NIRI_SOCKET", "DBUS_SESSION_BUS_ADDRESS",
                    "QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST", "QT_SCALE_FACTOR"):
            self.env.pop(key, None)
        bus = home / "bus"
        # No service directories: invoking Qt must not activate a document
        # portal/FUSE mount or the user's desktop services during cleanup.
        buscfg = home / "dbus.conf"
        buscfg.write_text(f'<busconfig><type>session</type><listen>unix:path={bus}</listen>'
                          '<policy context="default"><allow own="*"/><allow send_destination="*"/>'
                          '<allow receive_sender="*"/></policy></busconfig>')
        dbus = subprocess.Popen(["dbus-daemon", "--nofork", f"--config-file={buscfg}"],
                                env=self.env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(stop, dbus)
        wait(bus.is_socket, bool, "private bus")
        self.env["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path={bus}"
        swaycfg = home / "sway.config"
        swaycfg.write_text("xwayland disable\n"
                           f"output {A} mode --custom 1400x900@60Hz position 0 0 scale 1\n"
                           f"output {B} mode --custom 1920x1080@60Hz position 1400 0 scale 1.5\n")
        log = (home / "sway.log").open("w+")
        self.addCleanup(log.close)
        sway = subprocess.Popen(["sway", "-c", str(swaycfg)], env=self.env, stdout=log, stderr=log)
        self.addCleanup(stop, sway)
        def sockets():
            if sway.poll() is not None:
                self.fail((home / "sway.log").read_text()[-2000:])
            return [next((p for p in runtime.glob(glob) if p.is_socket()), None)
                    for glob in ("sway-ipc*.sock", "wayland-*")]
        ipc, display = wait(sockets, all, "headless compositor")
        self.env.update(SWAYSOCK=str(ipc), WAYLAND_DISPLAY=display.name)
        niri_fixture(self.env, home)
        self.shell_log = home / "shell.log"

    def run_sway(self, *args):
        p = subprocess.run(["swaymsg", "-r", *args], env=self.env, capture_output=True, timeout=4)
        self.assertEqual(p.returncode, 0, (args, p.stderr, p.stdout))
        return json.loads(p.stdout)

    def call(self, *args, target="monitorqa"):
        p = subprocess.run(["qs", "ipc", "-p", self.shell, "call", target, *args], env=self.env,
                           capture_output=True, text=True, timeout=4)
        return p.stdout.strip() if p.returncode == 0 else ""

    def state(self):
        raw = self.call("state")
        return json.loads(raw) if raw.startswith("{") else {}

    @contextlib.contextmanager
    def shell_session(self):
        with self.shell_log.open("w") as log:
            proc = subprocess.Popen(["qs", "-p", self.shell], env=self.env, stdout=log, stderr=log)
            try:
                def startup():
                    if proc.poll() is not None:
                        self.fail(self.shell_log.read_text()[-4000:])
                    return self.state()
                wait(startup, lambda s: len(s.get("screens", [])) == 2, "shell startup")
                yield
            except AssertionError:
                print(self.shell_log.read_text()[-2400:])
                raise
            finally:
                stop(proc)

    def pick(self, page, which, value):
        self.call("open", page, target="controlcenter")
        wait(lambda: self.call("press", which, value), lambda v: v == "true", f"{page} {which} {value}")

    def close_settings(self):
        if self.call("isOpen", target="controlcenter") == "true":
            self.call("toggle", target="controlcenter")

    def pigments(self, screen):
        p = subprocess.run(["grim", "-s", "1", "-t", "ppm", "-o", screen, "-"],
                           env=self.env, capture_output=True, timeout=5)
        self.assertEqual(p.returncode, 0, p.stderr.decode(errors="replace"))
        self.assertTrue(p.stdout.startswith(b"P6"))
        return [p.stdout.count(rgb) > 16 for rgb in (BAR_MARK, DOCK_MARK)]

    def test_move_hide_unplug_reconnect_and_restart(self):
        outputs = self.run_sway("-t", "get_outputs")
        self.assertEqual({o["name"]: o["scale"] for o in outputs if o["active"]}, {A: 1, B: 1.5})
        with self.shell_session():
            self.pick("bar", "target", A)
            self.pick("bar", "option", "local")
            self.pick("bar", "edge", "bottom")
            self.pick("bar", "target", B)
            self.pick("bar", "option", "local")
            self.pick("bar", "edge", "left")
            self.pick("dock", "target", A)
            self.pick("dock", "option", "local")
            self.pick("dock", "edge", "right")
            self.call("dockSize", "48")
            self.close_settings()
            self.call("reveal")
            s = wait(self.state, lambda s: s.get("bar") == [B, "left", True, 68, 720]
                     and s.get("dock") == [A, "right", True, 48, 0], "separate physical layer surfaces")
            self.assertEqual({n: (b, d) for n, b, d in s["edges"]}, {A: ("", "right"), B: ("left", "")})
            wait(lambda: self.pigments(A), lambda v: v == [False, True], "only dock painted on A")
            wait(lambda: self.pigments(B), lambda v: v == [True, False], "only bar painted on B")
            self.call("focusOn", B)
            self.call("openFromDock")
            wait(lambda: json.loads(self.call("overlayScreens")), lambda s: s[:2] == [True, A], "launcher stays on clicked dock")
            self.call("toggle", target="launcher")
            self.call("focusOn", A)
            self.call("calendar")
            wait(lambda: json.loads(self.call("overlayScreens")), lambda s: s[2:] == [True, B], "calendar stays on clicked bar")
            self.call("calendar")
            self.pick("bar", "option", "visible")
            self.close_settings()
            wait(self.state, lambda s: s["bar"][2] is False and s["dock"][2], "hide only bar on B")
            wait(lambda: self.pigments(B), lambda v: v == [False, False], "unmapped bar")
            self.pick("bar", "option", "visible")
            self.close_settings()
            self.assertTrue(self.run_sway("output", B, "disable")[0]["success"])
            wait(self.state, lambda s: len(s["screens"]) == 1 and s["bar"] == [A, "bottom", True, 1400, 52]
                 and s["fallback"] == [True, False] and s["dock"][4] == 52, "output removal and own A profile")
            self.call("reveal")
            wait(lambda: self.pigments(A), lambda v: v == [True, True], "both surfaces on fallback A")
            self.assertEqual(json.loads(self.bar_json.read_text())["preferredOutput"], B)
            self.assertTrue(self.run_sway("output", B, "enable")[0]["success"])
            wait(self.state, lambda s: len(s["screens"]) == 2 and s["bar"] == [B, "left", True, 68, 720]
                 and s["fallback"] == [False, False] and s["dock"][4] == 0, "return to preferred output")
            self.assertTrue(self.run_sway("output", A, "disable")[0]["success"])
            wait(self.state, lambda s: s["dock"] == [B, "bottom", True, 36, 68] and s["dockArea"] == [1280, 720]
                 and s["fallback"] == [False, True], "dock falls back without the disconnected profile")
            self.call("reveal")
            wait(lambda: self.pigments(B), lambda v: v == [True, True], "dock on fallback B")
            self.assertTrue(self.run_sway("output", A, "enable")[0]["success"])
            wait(self.state, lambda s: s["dock"] == [A, "right", True, 48, 0] and s["dockArea"] == [1400, 900],
                 "dock restores connector and local size")
        with self.shell_session():
            wait(self.state, lambda s: s["bar"] == [B, "left", True, 68, 720]
                 and s["dock"] == [A, "right", True, 48, 0], "restart")
            self.pick("dock", "option", "local")
            wait(self.state, lambda s: s["dock"] == [A, "bottom", True, 36, 0], "reset local settings")
            self.pick("dock", "target", "")
            wait(self.state, lambda s: s["preferred"][1] == "", "return to automatic placement")

    def test_bar_popup_releases_focus_on_unplug_and_stays_closed_on_return(self):
        def calendar():
            value = self.call("calendarState")
            return json.loads(value) if value else []

        with self.shell_session():
            self.pick("bar", "target", B)
            self.close_settings()
            self.call("focusOn", A)
            self.call("calendar")
            opened = [True, B, B, True]
            wait(calendar, lambda s: s == opened, "calendar interactive without a grab on its invoking monitor")
            # Losing or restoring the *other* monitor must not transfer/release this interactive popup.
            self.assertTrue(self.run_sway("output", A, "disable")[0]["success"])
            wait(self.state, lambda s: [v[0] for v in s.get("screens", [])] == [B], "unrelated monitor gone")
            self.assertEqual(calendar(), opened)
            self.assertTrue(self.run_sway("output", A, "enable")[0]["success"])
            wait(self.state, lambda s: len(s.get("screens", [])) == 2, "unrelated monitor restored")
            self.assertEqual(calendar(), opened)
            self.assertTrue(self.run_sway("output", B, "disable")[0]["success"])
            wait(self.state, lambda s: len(s.get("screens", [])) == 1 and s["bar"][:2] == [A, "top"], "fallback monitor")
            wait(calendar, lambda s: s and not s[0] and s[2:] == ["", False],
                 "unplug releases overlay and keyboard focus, rather than migrating them")
            self.call("toggle", target="calendar")
            wait(calendar, lambda s: s == [True, A, A, True], "new keyboard invocation uses the remaining output")
            self.call("toggle", target="calendar")
            wait(calendar, lambda s: s and not s[0] and not s[3], "keyboard invocation dismissed")
            self.assertTrue(self.run_sway("output", B, "enable")[0]["success"])
            wait(self.state, lambda s: len(s.get("screens", [])) == 2 and s["bar"][:2] == [B, "top"], "bar returned")
            self.assertFalse(calendar()[0], "a reconnect must not resurrect a dismissed popup")
            self.call("calendar")
            wait(calendar, lambda s: s == opened, "next explicit click uses restored monitor")
        self.assertNotRegex(self.shell_log.read_text(), r'CalendarPopup[^\n]*Binding loop detected for property "screen"')

    def test_scale_change_cancels_inflight_widget_move_and_resize(self):
        self.exercise_widget_scale_change(fixed_geometry=False)

    def test_fractional_surface_scale_cancels_gesture_at_fixed_logical_size(self):
        self.exercise_widget_scale_change(fixed_geometry=True)

    def exercise_widget_scale_change(self, fixed_geometry):
        # Use the same TestEvent pointer path that exercises the real drag and
        # corner handle controls elsewhere. This fixture alone owns both outputs.
        from test_widget_grid_input_ipc import HOOK as GRID_HOOK
        path = Path(self.shell)
        inject(path, "    id: rootShell\n", GRID_HOOK)
        for component in ("ClockPanel", "StatsPanel"):
            inject(path.parent / "widgets" / (component + ".qml"), "    id: root\n",
                   "    readonly property bool gridTestPressed: placement.dragging\n"
                   "    readonly property bool gridTestResizing: placement.resizing\n")

        def qa(*args):
            return self.call(*args, target="widgetgridqa")

        def widgets():
            value = qa("state")
            return json.loads(value) if value else {}

        # These two modes have identical logical dimensions (960x720). Apply
        # mode and scale in one output transaction, not two intermediate sizes.
        def set_fractional_mode(output, scale):
            modes = {1.25: "1200x900", 1.5: "1440x1080"}
            command = f"output {output} mode --custom {modes[scale]}@60Hz scale {scale}"
            self.assertTrue(self.run_sway(command)[0]["success"])

        if fixed_geometry:
            for output in (A, B):
                set_fractional_mode(output, 1.25)

        with self.shell_session():
            if qa("input") != "true":
                self.skipTest("Qt Quick TestEvent unavailable")
            qa("setup")
            qa("edit", "true")
            f = path.parent / "widget-config.json"
            wait(lambda: json.loads(f.read_text()) if f.is_file() else {},
                 lambda v: abs(v.get("clockX", 0) - .57) < .001 and abs(v.get("statsX", 0) - .09) < .001,
                 "initial widget positions persisted")
            for name, gesture in (("clock", "dragging"), ("stats", "resizing")):
                with self.subTest(name=name):
                    st = wait(widgets, lambda s: name in s and min(s[name]["rect"][2:]) > 50, "widget configured")
                    old = st[name]
                    current_scale = next(o["scale"] for o in self.run_sway("-t", "get_outputs") if o["name"] == old["screen"])
                    if fixed_geometry:
                        self.assertEqual(old["size"], [960, 720])
                        if old["windowDpr"] != current_scale:
                            self.skipTest("Backend does not expose the surface's fractional DPR")
                    x, y, w, h = old["rect"]
                    px, py = (x + w / 2, y + h / 2) if name == "clock" else (x + w - 9, y + h - 9)
                    before = f.read_bytes()
                    pos = (str(round(px)), str(round(py)))
                    end = (str(round(px + 60)), str(round(py + 40)))
                    self.assertEqual(qa("pointer", name, "down", *pos), "true")
                    try:
                        wait(widgets, lambda s: s[name][gesture], "widget's real pointer grab")
                        self.assertEqual(qa("pointer", name, "move", *end), "true")
                        wait(widgets, lambda s: s[name]["rect"] != st[name]["rect"], "gesture preview arrived")
                        if fixed_geometry:
                            scale = 1.5 if current_scale == 1.25 else 1.25
                            set_fractional_mode(old["screen"], scale)
                            new = wait(widgets, lambda s: s[name]["windowDpr"] == scale, "new fractional surface DPR")[name]
                            self.assertEqual(new["screen"], old["screen"])
                            self.assertEqual(new["size"], old["size"])
                            if new["screenDpr"] != old["screenDpr"]:
                                self.skipTest("Backend updates screen DPR too; not a surface-only signal")
                        else:
                            scale = 1 if current_scale == 1.25 else 1.25
                            self.assertTrue(self.run_sway("output", old["screen"], "scale", str(scale))[0]["success"])
                            new = wait(widgets, lambda s: s[name]["size"] != old["size"], "new logical output geometry")[name]
                    finally:
                        qa("pointer", name, "up", *end)
                    self.assertFalse(new[gesture], "old-coordinate gesture must be cancelled before release")
                    self.assertEqual(widgets()["savedPlacement"], st["savedPlacement"])
                    self.assertEqual(f.read_bytes(), before, "late release must not persist a stale edit")

    def test_bar_popup_stays_on_invoking_display_and_shortcut_uses_keyboard_display(self):
        inject(Path(self.shell), "    id: rootShell", """
            IpcHandler {
                target: "popupdisplayqa"
                function click(): void { networkPopup.toggleFromBar() }
                function state(): string {
                    const p = networkPopup, c = p.contentItem.children.find(w => w instanceof BarPopupSurface)
                    return JSON.stringify([p.visible, p.screen?.name ?? "", p.barEdge, p.revealProgress,
                                           Math.round(c.x+c.width/2), Math.round(c.y+c.height/2), p.width, p.height,
                                           p.closing, p.keyboardActive, p.pointerFocused, p.keyboardRequested,
                                           c.opacity, c.scale, p.popupTravel, c.GraphicsInfo.api, c.transform.length,
                                           !!p.contentItem.Window.window, p.contentItem.Window.window?.visible ?? false,
                                           p.backingWindowVisible, p.devicePixelRatio, c.Screen.name, c.Screen.devicePixelRatio,
                                           c.visible, c.width, c.height,
                                           c.children.find(item => item.objectName === "popupPixelMarker")?.visible ?? false])
                }
            }
        """)
        inject(Path(self.shell).parent / "NetworkPopup.qml", "        id: card", """
            Rectangle { objectName: "popupPixelMarker"; z: 1000; anchors.centerIn: parent; width: 10; height: 10; color: "#b118b6" }
        """)
        def state():
            return json.loads(self.call("state", target="popupdisplayqa"))
        marker = POPUP_MARK

        def capture(output, scale="1"):
            return subprocess.run(["grim", "-s", scale, "-t", "ppm", "-o", output, "-"], env=self.env,
                                  check=True, capture_output=True, timeout=5).stdout

        def painted(output):
            return popup_marker_count(capture(output)) > 16

        def pixel_diagnostics():
            current = state()
            for output, scale in ((A, "1"), (B, "1"), (B, "1.5")):
                raw = capture(output, scale)
                match = re.match(rb"P6\s+(\d+)\s+(\d+)\s+255\n", raw)
                if not match:
                    print("popup framebuffer header", output, scale, raw[:32])
                    continue
                w, h = map(int, match.groups())
                pixels = raw[match.end():]
                x, y = (round(current[i] * float(scale)) for i in (4, 5))
                sample = Counter(pixels[(r*w+c)*3:(r*w+c)*3+3]
                                 for r in range(max(0,y-24), min(h,y+25))
                                 for c in range(max(0,x-24), min(w,x+25)))
                nearest = sorted(sample, key=lambda rgb: sum((a-b)**2 for a,b in zip(rgb, marker)))[:5]
                print("popup framebuffer", output, scale, (w,h), "exact marker count", raw.count(marker),
                      "±1 aligned marker count", popup_marker_count(raw),
                      "center", (x,y), "common", [(rgb.hex(), n) for rgb,n in sample.most_common(8)],
                      "nearest", [(rgb.hex(), sample[rgb]) for rgb in nearest])
                out = os.environ.get("FENESTRA_TEST_DIAGNOSTICS")
                if out:
                    Path(out).mkdir(parents=True, exist_ok=True)
                    (Path(out) / f"popup-{output}-scale-{scale}.ppm").write_bytes(raw)
            print("popup diagnostics state", current)

        def painting():
            # Keep the native pixels requirement, but report live QML state
            # too: a closed layer differs from a mapped but unpainted card.
            return [painted(A), painted(B)], state()

        with self.shell_session():
            self.pick("bar", "target", B)
            self.close_settings()
            wait(self.state, lambda s: s["bar"][:3] == [B, "top", True] and s["bar"][3] == 1280, "bar mapped on B")
            self.call("focusOn", A)
            self.call("click", target="popupdisplayqa")
            wait(state, lambda s: s[:4] == [True, B, "top", 1], "click opens on the bar's output")
            try:
                wait(painting, lambda s: s[0] == [False, True] and s[1][:4] == [True, B, "top", 1],
                     "card painted only on B")
            except AssertionError:
                pixel_diagnostics()
                raise
            self.call("toggle", target="networkpopup")
            wait(state, lambda s: not s[0], "click-opened popup dismissed")
            self.call("toggle", target="networkpopup")
            s = wait(state, lambda s: s[:4] == [True, A, "", 1], "shortcut opens on focused A")
            self.assertAlmostEqual(s[4], s[6]/2, delta=1)
            self.assertAlmostEqual(s[5], s[7]/2, delta=1, msg="no bar on this output to anchor against")
            try:
                wait(painting, lambda s: s[0] == [True, False] and s[1][:4] == [True, A, "", 1],
                     "card painted only on A")
            except AssertionError:
                pixel_diagnostics()
                raise
            self.call("focusOn", B)
            self.assertEqual(state()[1], A, "do not move an open popup when keyboard focus changes")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.loadTestsFromName(__name__ + ".MonitorPlacementTest.test_bar_popup_stays_on_invoking_display_and_shortcut_uses_keyboard_display")
