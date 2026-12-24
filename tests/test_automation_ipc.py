"""Real Control Center/editor/rule overlays on a private compositor and bus."""
import datetime as dt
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

# Test-only access to the already displayed editor and normal buttons. Never
# expose a writable IPC test target in the shipped shell.
ROOT_HOOK = """
    IpcHandler {
        target: "scenarioqa"
        function snapshot(): string {
            const s = AutomationService, p = controlCenter.activePage
            return JSON.stringify({ready:s.ready, forced:s.forcedOff, busy:s.busy, off:!s.config.enabled,
                ruleCount:s.config.rules.length, paused:s.paused, base:Theme.uiStyle, style:Theme.renderStyle,
                motion:Theme.motionEnabled, dnd:NotificationService.dnd, manual:NotificationService.manualDnd,
                screens:s.forcedOff ? [] : s.context().monitors, clock:s.clockValue,
                editor:p?.qaState ? p.qaState() : null, error:s.errorCode})
        }
        function edit(op:string, arg:string): string {
            return controlCenter.activePage?.qaAct(op, arg) || ""
        }
        function context(app:string, space:string): void {
            NiriService.focusedWindow = app ? {app_id:app} : null
            NiriService.allWorkspaces = space ? [{name:space, is_focused:true}] : []
        }
        function flap(): void {
            NiriService.focusedWindow = {app_id:"video"}; NiriService.focusedWindow = null
        }
        function lang(): void { I18n.select("en") }
    }
"""
PAGE_HOOK = """
    function qaState() {return {shown:opened, popup:editor.opened, preview:editor.preview(), nav:gridNavigation.count, error:notice}}
    function qaAct(op,arg) {
        if (op === "new") addTile.activate()
        if (op === "open") gridNavigation.itemAt(gridNavigation.count - AutomationService.config.rules.length + Number(arg)).activate()
        if (op === "set") { const r = JSON.parse(arg); kind.currentIndex = r.k; effect.currentIndex = r.a; field.text = r.v }
        if (op === "save") { if (saveRuleButton.enabled) saveRuleButton.clicked() }
        if (op === "cancel") editor.close()
        if (op === "up") { if (moveUpButton.enabled) moveUpButton.clicked() }
        if (op === "enable") enableTile.activate()
        if (op === "pause") pauseTile.activate()
        if (op === "timePreview") {
            const c=AutomationService.context()
            return JSON.stringify(["21:59","22:00","23:59","00:00","06:59","07:00"].map(x =>
                Rules.matches({trigger:"time",value:"22:00-07:00"}, Object.assign({},c,{clock:x}))))
        }
        return editor.preview()
    }
"""


def inject(path, marker, hook):
    source = path.read_text()
    if source.count(marker) != 1:
        raise AssertionError(f"Unrecognized QML hook in {path.name}")
    path.write_text(source.replace(marker, marker + hook))


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires private Wayland display and bus")
class ScenarioIpcTests(unittest.TestCase):
    def setUp(self):
        runtime = Path(os.getenv("XDG_RUNTIME_DIR", "")).resolve()
        login = Path(f"/run/user/{os.getuid()}")
        display = Path(os.getenv("WAYLAND_DISPLAY", "wayland-0"))
        bus = os.getenv("DBUS_SESSION_BUS_ADDRESS", "")
        if runtime == login or (runtime / display).resolve().parent != runtime or not bus or str(login / "bus") in bus:
            self.skipTest("an isolated XDG_RUNTIME_DIR, Wayland display and session bus are required")
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        home = Path(self.tmp.name)
        self.shell = shutil.copytree(SHELL, home / ".config/quickshell")
        self.style = self.shell / "ui-style.json"
        self.notification = self.shell / "notification-config.json"
        for p in (self.style, self.notification):
            p.write_bytes(p.with_suffix(".default.json").read_bytes())
        self.rules = self.shell / "automation.json"
        inject(self.shell / "shell.qml", "    id: rootShell\n", ROOT_HOOK)
        inject(self.shell / "controlcenter/CCAutomationPage.qml", "    id: automationPage\n", PAGE_HOOK)
        stubs = home / "bin"; stubs.mkdir()
        for name in ("checkupdates", "pacman", "cliphist", "curl", "nmcli", "bluetoothctl",
                     "powerprofilesctl", "wpctl", "pactl", "playerctl"):
            (stubs / name).symlink_to("/bin/false")
        self.env = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(home / ".config"),
                        XDG_STATE_HOME=str(home / "state"), XDG_CACHE_HOME=str(home / "cache"),
                        XDG_DATA_HOME=str(home / "data"), PATH=f"{stubs}:{os.environ['PATH']}",
                        FENESTRA_NO_SHELL_UPDATE_CHECK="1", NIRI_SOCKET="",
                        DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/no-system-bus", NO_COLOR="1")
        for key in list(self.env):
            if key.startswith("FENESTRA_FOCUS_") or key in ("QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST", "FENESTRA_NO_AUTOMATION"):
                self.env.pop(key)
        niri_fixture(self.env, home)
        self.log = home / "qa.log"
        self.proc = None
        self.addCleanup(self.stop)

    def start(self):
        self.stream = self.log.open("w")
        self.proc = subprocess.Popen(["qs", "-p", str(self.shell / "shell.qml")], env=self.env,
                                     stdout=self.stream, stderr=self.stream)
        self.wait(lambda s: s["ready"] or s["forced"])
        self.ipc("scenarioqa", "lang")
        self.ipc("controlcenter", "open", "automation")
        self.assertEqual(self.ipc("controlcenter", "current"), "automation")
        self.wait(lambda s: s["editor"] and s["editor"]["shown"])

    def stop(self):
        if self.proc is None:
            return
        self.proc.terminate()
        try:
            self.proc.wait(4)
        except subprocess.TimeoutExpired:
            self.proc.kill(); self.proc.wait()
        self.stream.close(); self.proc = None

    def ipc(self, *args, check=True):
        result = subprocess.run(["qs", "ipc", "-p", str(self.shell / "shell.qml"), "call", *args],
                                env=self.env, capture_output=True, text=True, timeout=4)
        if check:
            self.assertEqual(result.returncode, 0, (args, result.stderr, result.stdout, self.log.read_text()[-1400:]))
        return result.stdout.strip()

    def wait(self, pred=lambda s: not s["busy"], timeout=7):
        until = time.monotonic() + timeout
        state = {}
        while self.proc.poll() is None and time.monotonic() < until:
            reply = self.ipc("scenarioqa", "snapshot", check=False)
            if reply.startswith("{"):
                state = json.loads(reply)
                if pred(state):
                    return state
            time.sleep(.045)
        self.fail(f"Timeout or shell exited; last state={state}; log={self.log.read_text()[-3400:]}")

    def act(self, action, arg=""):
        return self.ipc("scenarioqa", "edit", action, arg)

    def draft(self, trigger, value, action):
        self.act("new"); self.wait(lambda s: s["editor"]["popup"])
        return self.act("set", json.dumps(dict(k=trigger, v=value, a=action)))

    def save(self, count):
        self.act("save")
        return self.wait(lambda s: s["ruleCount"] == count and not s["busy"] and not s["editor"]["popup"])

    def test_real_editor_priority_overrides_restore_and_restart(self):
        self.start()
        self.assertEqual(self.wait()["base"], "material")
        self.ipc("scenarioqa", "context", "video", "desk")
        # A preview can match without ever creating a file or altering presentation.
        self.assertIn("would win", self.draft(0, "video", 0))
        self.act("cancel"); self.wait(lambda s: not s["editor"]["popup"])
        self.assertFalse(self.rules.exists())
        for i, (kind, value, action) in enumerate([(0,"video",0), (1,"desk",2), (0,"video",3), (0,"video",4)]):
            preview = self.draft(kind, value, action)
            if i == 1: self.assertIn("earlier rule", preview)
            self.save(i+1)
        self.assertEqual(self.wait()["style"], "material")
        self.assertFalse(json.loads(self.rules.read_text())["enabled"])
        initial = [p.read_bytes() for p in (self.style, self.notification)]
        self.act("enable")
        self.wait(lambda s: s["style"] == "classic" and not s["motion"] and s["dnd"] and not s["manual"])
        # User-controlled precedence without changing the saved order.
        self.act("pause")
        self.wait(lambda s: s["paused"] and s["style"] == "material" and s["motion"] and not s["dnd"])
        self.assertEqual([p.read_bytes() for p in (self.style, self.notification)], initial)
        self.act("pause")
        self.wait(lambda s: s["style"] == "classic")
        self.act("open", "1"); self.wait(lambda s: s["editor"]["popup"])
        self.act("up"); self.wait(lambda s: s["style"] == "glass" and not s["editor"]["popup"])
        self.assertEqual(json.loads(self.rules.read_text())["rules"][0]["trigger"], "workspace")
        self.ipc("style", "set", "material"); self.ipc("dnd", "set", "off")
        self.wait(lambda s: s["style"] == "material" and not s["motion"] and not s["dnd"])
        self.ipc("scenarioqa", "context", "", "")
        self.wait(lambda s: s["motion"] and not s["dnd"])
        self.ipc("scenarioqa", "flap"); time.sleep(.38)
        self.assertFalse(self.wait()["dnd"])
        self.ipc("scenarioqa", "context", "video", "desk")
        self.wait(lambda s: s["style"] == "glass" and s["dnd"] and not s["motion"])
        self.stop(); self.start()
        self.ipc("scenarioqa", "context", "video", "desk")
        self.wait(lambda s: s["ruleCount"] == 4 and s["style"] == "glass" and s["dnd"])
        # A malformed hot-reload never rewrites the file; all overlays fail closed.
        self.rules.write_text('{"broken": true}')
        self.wait(lambda s: not s["ready"] and s["style"] == s["base"] and not s["dnd"] and s["motion"])
        self.assertEqual(self.rules.read_text(), '{"broken": true}')
        self.assertNotRegex(self.log.read_text(), r"(?:TypeError|ReferenceError|Binding loop)[^\n]*[Aa]utomation|[Aa]utomation[^\n]*(?:TypeError|ReferenceError|Binding loop)")

    def test_real_clock_and_connected_output(self):
        self.start()
        state = self.wait(lambda s: s["clock"] and s["screens"])
        self.assertEqual(json.loads(self.act("timePreview")), [False, True, True, True, True, False])
        now = dt.datetime.strptime(state["clock"], "%H:%M")
        bounds = "-".join((now + dt.timedelta(hours=k)).strftime("%H:%M") for k in (-1, 1))
        self.assertIn("would win", self.draft(3, bounds, 4))
        self.save(1)
        self.assertIn("would win", self.draft(2, state["screens"][0], 3))
        self.save(2)
        self.assertIn("does not match", self.draft(2, "nonexistent-output", 0))
        self.act("cancel"); self.wait(lambda s: not s["editor"]["popup"])
        self.act("enable")
        self.wait(lambda s: not s["motion"] and s["dnd"] and s["style"] == "material")
        self.act("enable")
        self.wait(lambda s: s["motion"] and not s["dnd"])

    def test_safe_mode_explicitly_blocks_saved_enabled_rules(self):
        self.rules.write_text(json.dumps({"version":1,"enabled":True,"rules":[{"id":"r","enabled":True,
                              "trigger":"app","value":"video","action":"dnd"}]}))
        before = self.rules.read_bytes()
        self.env["FENESTRA_NO_AUTOMATION"] = "1"
        self.start(); self.ipc("scenarioqa", "context", "video", "")
        time.sleep(.35)
        self.assertTrue(self.wait()["forced"]); self.assertFalse(self.wait()["dnd"])
        self.assertEqual(self.rules.read_bytes(), before)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
