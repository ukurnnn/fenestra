"""Drive the page's keyboard actions using a disposable shell and the fake Niri backend."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import threading
import time
import unittest

from qml_fixture import niri_fixture

from test_profiles_ui import FakeNiri


SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class ProfileQmlTests(unittest.TestCase):
    def test_present_preview_confirm_and_reverse_rule(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            cfg = home / ".config"
            shell = shutil.copytree(SHELL, cfg / "quickshell")
            # The root integration registers these in the production qmldirs.
            for registry, declaration in ((shell / "qmldir", "ProfileDockRules 1.0 ProfileDockRules.qml"),
                                          (shell / "controlcenter/qmldir", "CCProfilesPage 1.0 CCProfilesPage.qml")):
                if declaration not in registry.read_text().splitlines():
                    with registry.open("a") as out:
                        out.write("\n" + declaration + "\n")
            # This controller implements the public CC keyboard/page interface; no host services.
            (shell / "shell.qml").write_text("""
import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "controlcenter"
ShellRoot {
    QtObject {
        id: ctl
        property bool visible: true
        property string currentPage: "profiles"
        property var activePage: studio
        property int contentFocusIndex: 0
        property string navZone: "content"
        readonly property color labelInk: "#eeeeee"
        readonly property color detailInk: "#aaaaaa"
        function selectPage(id) { currentPage = id }
    }
    FloatingWindow {
        visible: true
        implicitWidth: 540; implicitHeight: 420
        CCProfilesPage { id: studio; cc: ctl }
    }
    ProfileDockRules { id: rules }
    IpcHandler {
        target: "profilestest"
        function state(): string {
            const nav = studio.gridNavigation
            const names = []
            for (let i=0; i<nav.count; i++) names.push(nav.itemAt(i)?.Accessible.name || "")
            return JSON.stringify({ section: studio.section, form: studio.form, busy: studio.busy,
                selected: studio.selectedName, preview: studio.preview, notice: studio.notice,
                suppressed: rules.suppressed, names, catalog: studio.catalog, ready: studio.formReady,
                focus: names[ctl.contentFocusIndex] || "" })
        }
        function press(label: string): void {
            const nav = studio.gridNavigation
            for (let i=0; i<nav.count; i++) {
                const b = nav.itemAt(i)
                if (b?.Accessible.name === label && b.enabled) {
                    ctl.contentFocusIndex = i
                    if (typeof b.activate === "function") b.activate()
                    else if (typeof b.clicked === "function") b.clicked()
                    return
                }
            }
        }
        function fill(value: string): void {
            for (let i=0; i<studio.gridNavigation.count; i++) {
                let b = studio.gridNavigation.itemAt(i)
                if (b && (b.Accessible.name === "Copy name" || b.Accessible.name === "Application ID")) {
                    b.text = value
                    return
                }
            }
        }
        function language(): void { I18n.select("en") }
        function app(id: string): void { NiriService.focusedWindow = {app_id:id} }
    }
}
""")
            qs = shutil.which("qs")
            self.assertIsNotNone(qs)
            # Do not let the singleton's optional helpers reach any real service.
            binary = home / "bin"; binary.mkdir()
            (binary / "python3").symlink_to(shutil.which("python3"))
            for name in ("niri", "curl", "bash", "sh", "which", "test"):
                (binary / name).symlink_to("/usr/bin/false")
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(cfg), XDG_CACHE_HOME=str(home / "cache"),
                       XDG_STATE_HOME=str(home / "state"), XDG_DATA_HOME=str(home / "data"),
                       NIRI_SOCKET=str(home / "fake.sock"), NO_COLOR="1", PATH=str(binary))
            for key in ("QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"):
                env.pop(key, None)
            niri_fixture(env)
            server = FakeNiri(env["NIRI_SOCKET"])
            threading.Thread(target=server.serve_forever, kwargs={"poll_interval": .025}, daemon=True).start()

            def ipc(*args):
                return subprocess.run([qs, "ipc", "call", "profilestest", *args], env=env, cwd=home,
                                      capture_output=True, text=True, timeout=4)

            def wait(**values):
                deadline = time.monotonic() + 8
                state = {}
                while time.monotonic() < deadline and proc.poll() is None:
                    result = ipc("state")
                    if result.returncode == 0 and result.stdout.startswith("{"):
                        state = json.loads(result.stdout)
                        if not state["busy"] and all(state[k] == v for k, v in values.items()):
                            return state
                    time.sleep(.035)
                self.fail(f"Timeout: expected {values}: {state}")

            def press(label):
                state = wait()
                self.assertIn(label, state["names"])
                self.assertEqual(ipc("press", label).returncode, 0)
                time.sleep(.09)

            with (home / "shell.log").open("w+") as log:
                proc = subprocess.Popen([qs], env=env, cwd=home, stdout=log, stderr=log)
                try:
                    wait()
                    ipc("language")
                    # The test selected EN. These are the real controls’ accessible names.
                    self.assertIn("Profiles", wait()["names"])
                    press("Sessions"); wait(section="session")
                    press("+ Save current"); wait(form="save")
                    ipc("fill", "my-desk"); wait(ready=True)
                    press("Save copy")
                    self.assertIn("my-desk", wait(form="", selected="my-desk")["names"])
                    server.windows[0]["workspace_id"] = 20
                    press("Preview")
                    got = wait()
                    self.assertEqual(got["preview"]["count"], 1)
                    self.assertEqual(got["focus"], "Back")
                    self.assertEqual(server.actions, [])
                    press("Back"); wait(preview=None)
                    self.assertEqual(server.actions, [])
                    press("Preview"); wait()
                    press("Move windows")
                    after = wait(preview=None)
                    self.assertEqual(len(server.actions), 1)
                    self.assertTrue(any(x.startswith("before-") for x in after["catalog"]["sessions"]))
                    # The hide-dock rule does not write dock-config.json and deactivates on focus change.
                    press("Rules"); wait(section="rules")
                    press("+ Add rule"); wait(form="addRule")
                    ipc("fill", "studio.example"); wait(ready=True)
                    press("Enable rule"); wait(form="")
                    ipc("app", "studio.example"); wait(suppressed=True)
                    ipc("app", "studio.example.other"); wait(suppressed=False)
                    ipc("app", "studio.example"); wait(suppressed=True)
                    press("studio.example"); press("Remove…"); press("Yes, remove")
                    wait(suppressed=False)
                    self.assertFalse((shell / "dock-config.json").exists())
                    log.seek(0)
                    self.assertNotRegex(log.read(), r"(?:TypeError|ReferenceError|Binding loop|Cannot assign)[^\n]*CCProfilesPage|CCProfilesPage[^\n]*(?:TypeError|ReferenceError|Binding loop|Cannot assign)")
                except Exception:
                    log.seek(0)
                    print(log.read()[-5000:])
                    raise
                finally:
                    proc.terminate()
                    try:
                        proc.wait(timeout=4)
                    except subprocess.TimeoutExpired:
                        proc.kill(); proc.wait()
                    server.shutdown(); server.server_close()
