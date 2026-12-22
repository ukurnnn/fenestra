import os
from pathlib import Path
import unittest
import test_in_shell_update as fixture
up = fixture.up

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class RealUpdaterTests(unittest.TestCase):
    setUp = fixture.UpdaterTests.setUp
    git = fixture.UpdaterTests.git
    run_update = fixture.UpdaterTests.run_update
    # Only the actual restart scenario is duplicated in Wayland CI.
    require_exchange = fixture.UpdaterTests.require_exchange

    def test_real_private_shell_restart(self):
        self.require_exchange()
        runtime = Path(os.environ.get("XDG_RUNTIME_DIR", "")).resolve()
        login = Path(f"/run/user/{os.getuid()}")
        display = Path(os.environ.get("WAYLAND_DISPLAY", "wayland-0"))
        bus = os.environ.get("DBUS_SESSION_BUS_ADDRESS", "")
        if runtime == login or (runtime / display).resolve().parent != runtime or not bus or f"{login}/bus" in bus:
            self.skipTest("requires private compositor and bus")
        shell = up.Shell(self.target)
        def cleanup():
            try: shell.stop_new()
            except Exception: pass
        self.addCleanup(cleanup)
        shell.start()
        old_id = shell.one()
        _, state = self.run_update(shell)
        self.assertEqual(state["phase"], "done", state)
        self.assertEqual(up.marker(self.target), self.new)
        self.assertNotEqual(shell.one(), old_id)
        up.manual_rollback(self.target, self.state, state, self.new, shell)
        self.assertEqual(up.read_record(self.state)["phase"], "rollback-done")
        self.assertEqual(up.marker(self.target), self.old)

    def test_real_invalid_release_recovers_previous_shell(self):
        self.require_exchange()
        runtime = Path(os.environ.get("XDG_RUNTIME_DIR", "")).resolve()
        login = Path(f"/run/user/{os.getuid()}")
        display = Path(os.environ.get("WAYLAND_DISPLAY", "wayland-0"))
        bus = os.environ.get("DBUS_SESSION_BUS_ADDRESS", "")
        if runtime == login or (runtime / display).resolve().parent != runtime or not bus or f"{login}/bus" in bus:
            self.skipTest("requires private compositor and bus")
        (self.repo / "shell/shell.qml").write_text("not valid QML !!!")
        self.git("add", "."); self.git("commit", "-qm", "broken")
        self.new = self.git("rev-parse", "HEAD").strip()
        self.git("update-ref", "refs/remotes/origin/master", self.new)
        shell = up.Shell(self.target)
        def cleanup():
            try: shell.stop_new()
            except Exception: pass
        self.addCleanup(cleanup)
        shell.start()
        _, state = self.run_update(shell)
        self.assertEqual(state["phase"], "rolled-back", state)
        self.assertEqual(up.marker(self.target), self.old)
        self.assertEqual(shell.run("ipc", "-p", str(self.target), "call", "controlcenter", "isOpen").stdout.strip(), "false")


import json
import test_bar_edges_ipc as display

UI_HOOK = '''
    IpcHandler {
        target: "updateqa"
        function state(): string {
            const p = controlCenter.activePage
            return JSON.stringify({page:controlCenter.currentPage, pending:p?.pendingAction ?? "",
                canUpdate:ShellUpdatesService.canInstall, canRollback:ShellUpdatesService.canRollback,
                phase:ShellUpdatesService.updateInfo.phase ?? "", updating:ShellUpdatesService.updating})
        }
        function click(index: int): bool {
            const button = controlCenter.activePage?.gridNavigation?.itemAt(index)
            if (!button?.enabled) return false
            button.activate(); return true
        }
    }
'''


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class UpdateUiTests(unittest.TestCase):
    def test_confirmation_and_detached_worker_arguments(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        home = Path(shell.env["HOME"])
        trace = home / "actions.json"
        target = Path(shell.shell).parent
        shell.env.pop("FENESTRA_NO_SHELL_UPDATE_CHECK", None)
        old, new = "a" * 40, "b" * 40
        (target / "tools/shell_updates.py").write_text(
            "import json\nprint(json.dumps(" + repr({"status":"behind","installed":old,"remote":new,"count":1,"commits":[],"dirty":False}) + "))\n")
        (target / "tools/in_shell_update.py").write_text('''import json, sys, os
from pathlib import Path
trace = Path(os.environ['HOME']) / 'actions.json'
old, new = 'a'*40, 'b'*40
if sys.argv[1] == 'status':
    a = json.loads(trace.read_text()) if trace.exists() else []
    print(json.dumps(dict(available=True, revision=new if a and a[-1][0]=='apply' else old,
        busy=False, phase='done' if a else 'idle', operation=a[-1][1] if a else '', rollbackAvailable=bool(a))))
else:
    a = json.loads(trace.read_text()) if trace.exists() else []
    a.append(sys.argv[1:]); trace.write_text(json.dumps(a))
''')
        display.inject(Path(shell.shell), "    id: rootShell\n", UI_HOOK)
        def call(*args): return shell.call(*args, target="updateqa")
        def state(): return json.loads(call("state"))
        with shell.shell_session():
            shell.call("open", "shellupdates", target="controlcenter")
            display.until(state, lambda s: s.get("canUpdate"), "updater available")
            self.assertEqual(call("click", "2"), "true")
            self.assertEqual(state()["pending"], "update")
            self.assertFalse(trace.exists())
            self.assertEqual(call("click", "3"), "true")
            self.assertEqual(state()["pending"], "")
            self.assertFalse(trace.exists())
            self.assertEqual(call("click", "2"), "true")
            self.assertEqual(call("click", "2"), "true")
            display.until(state, lambda s: s.get("phase") == "done" and not s.get("updating"), "detached update completed")
            args = json.loads(trace.read_text())
            self.assertEqual(args[0][0], "apply")
            self.assertEqual(args[0][2:], [old, new])
            self.assertTrue(state()["canRollback"])
            self.assertEqual(call("click", "3"), "true")
            self.assertEqual(state()["pending"], "rollback")
            self.assertEqual(len(json.loads(trace.read_text())), 1)
            self.assertEqual(call("click", "2"), "true")
            display.until(lambda: json.loads(trace.read_text()), lambda a: len(a) == 2, "rollback command")
            self.assertEqual(json.loads(trace.read_text())[1][0::2], ["rollback", new])
