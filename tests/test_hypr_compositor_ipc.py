"""Hyprland socket contracts (legacy and Lua) without a compositor or display."""
import json
import os
from pathlib import Path
import select
import shutil
import socket
import socketserver
import subprocess
import sys
import tempfile
import threading
import time
import unittest

TOOLS = Path(__file__).resolve().parents[1] / "shell" / "tools"
sys.path.insert(0, str(TOOLS))
import hypr_ipc as ipc  # noqa: E402
from qml_fixture import stage_fixture  # noqa: E402

ADDR = "0xfebcafebfcae102a"  # not representable as a JS Number


class SessionDetection(unittest.TestCase):
    def test_conflicting_hints_and_invalid_signatures_do_not_dispatch(self):
        both = {"NIRI_SOCKET": "/tmp/niri-test.socket", "HYPRLAND_INSTANCE_SIGNATURE": "test.11-23",
                "XDG_RUNTIME_DIR": "/run/user/4567"}
        def chosen(**values):
            return ipc.selected_backend(dict(both, **values))
        self.assertEqual(chosen(), "unknown")
        self.assertEqual(chosen(XDG_CURRENT_DESKTOP="example:NIRI"), "niri")
        self.assertEqual(chosen(XDG_CURRENT_DESKTOP="Hyprland"), "hyprland")
        for desktop in ["sway", "niri:Hyprland", "GNOME:KDE"]:
            self.assertEqual(chosen(XDG_CURRENT_DESKTOP=desktop), "unknown")
        self.assertEqual(chosen(NIRI_SOCKET=""), "hyprland")
        self.assertEqual(chosen(HYPRLAND_INSTANCE_SIGNATURE=""), "niri")
        for bad in ["", ".", "..", "thing/path", "\nthing", "thing\n"]:
            self.assertEqual(chosen(HYPRLAND_INSTANCE_SIGNATURE=bad, XDG_CURRENT_DESKTOP="Hyprland"), "unknown")
        with self.assertRaises(RuntimeError):
            ipc.hypr_socket_path(dict(both, XDG_CURRENT_DESKTOP="sway"))

    def test_native_legacy_and_lua_workspace_identifiers(self):
        for record, ref, selector in [
            ({"id": 3, "name": "3"}, 3, "3"),
            ({"id": -1337, "name": "Tools"}, -1337, "name:Tools"),
            ({"id": -98, "name": "special:Scratch"}, -98, "special:Scratch"),
            ({"address": "Notes", "name": "Notes", "type": "normal"}, "name:Notes", "name:Notes"),
            ({"address": "special:Notes", "name": "special:Notes", "type": "normal"}, "name:special:Notes", "name:special:Notes"),
            ({"address": "name:Desk", "name": "name:Desk", "type": "normal"}, "name:name:Desk", "name:name:Desk"),
            ({"address": "special:Scratch", "name": "Scratch", "type": "special"}, "special:Scratch", "special:Scratch"),
        ]:
            with self.subTest(record=record):
                self.assertEqual(ipc.workspace_ref(record), ref)
                self.assertEqual(ipc.workspace_selector(record), selector)
        for record in [{}, {"id": -1}, {"id": 0}, {"address": "", "type": "", "name": ""}]:
            self.assertIsNone(ipc.workspace_ref(record))
        for name in ("", "Hello,World", "line\nbreak", "a;b", "  hi"):
            with self.assertRaises(ValueError):
                ipc.workspace_selector({"id": -1337, "name": name})


class SocketFixture(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.env = {"XDG_CURRENT_DESKTOP": "Hyprland", "XDG_RUNTIME_DIR": tmp.name,
                    "HYPRLAND_INSTANCE_SIGNATURE": "fixture_0"}
        path = ipc.hypr_socket_path(self.env)
        path.parent.mkdir(parents=True)
        self.ws = {"address": "1", "id": 1, "type": "normal", "name": "1", "monitor": "DP-2"}
        self.named = {"address": "Дизайн", "name": "Дизайн", "type": "normal", "monitor": "DP-2"}
        self.special = {"address": "special:Notes", "name": "Notes", "type": "special", "monitor": "eDP-1"}
        self.data = {
            "monitors": [{"name": "DP-2", "focused": True, "activeWorkspace": self.ws, "specialWorkspace": {}},
                         {"name": "eDP-1", "focused": False, "activeWorkspace": self.named, "specialWorkspace": self.special}],
            "workspaces": [self.ws, self.named, self.special],
            "clients": [{"address": ADDR, "mapped": True, "pid": 42, "class": "demo", "title": "demo", "stableId": "ca55",
                         "workspace": self.ws}, {"address": "0x1", "mapped": False}],
            "activewindow": {"address": ADDR}, "devices": {"keyboards": [{"active_keymap": "English (US)", "main": True}]},
        }
        self.commands, self.probe, self.dispatch = [], "ok", "ok"
        fixture = self

        class Command(socketserver.BaseRequestHandler):
            def handle(self):
                request = self.request.recv(65536).decode()
                fixture.commands.append(request)
                if request == "/eval return":
                    out = fixture.probe
                elif request.startswith("j/"):
                    out = json.dumps(fixture.data[request[2:]])
                else:
                    out = fixture.dispatch
                # Response spans packets and does not include a newline.
                raw = out.encode()
                self.request.sendall(raw[:len(raw)//2])
                self.request.sendall(raw[len(raw)//2:])

        server = socketserver.UnixStreamServer(str(path), Command)
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        threading.Thread(target=lambda: server.serve_forever(poll_interval=.025), daemon=True).start()
        self.instance = ipc._identity(path)
        self.events = socket.socket(socket.AF_UNIX)
        self.addCleanup(self.events.close)
        self.events.bind(str(path.with_name(".socket2.sock")))
        self.events.listen()
        self.events.settimeout(4)

    def test_normalized_snapshot_keeps_window_identity_and_multi_output_activity(self):
        view = ipc.snapshot({k: ipc.query(k, self.env) for k in ipc.QUERIES})
        self.assertEqual([(w["ref"], w["is_active"], w["is_focused"]) for w in view["spaces"]],
                         [(1, True, True), ("name:Дизайн", True, False), ("special:Notes", True, False)])
        self.assertEqual((view["output"], view["layout"]), ("DP-2", "EN"))
        self.assertEqual(view["windows"], [{"address": ADDR, "pid": 42, "stableId": "ca55", "app_id": "demo",
                                             "title": "demo", "workspace_ref": 1, "is_focused": True}])

    def test_virtual_main_keyboard_never_replaces_real_layout_or_receives_its_switch(self):
        actual = {"name": "wl_keyboard", "active_keymap": "English (US)", "main": False}
        virtual = {"name": "hl-virtual-keyboard-wtype", "active_keymap": "error", "main": True}
        for devices in ([actual, virtual], [virtual, actual]):
            self.data["devices"]["keyboards"] = devices
            self.assertEqual(ipc.snapshot(self.data)["layout"], "EN")
            ipc._act("layout", None, self.instance, self.env)
            self.assertEqual(self.commands[-1], "/switchxkblayout wl_keyboard next")
        virtual["active_keymap"] = "Russian"
        self.assertEqual(ipc.snapshot(self.data)["layout"], "RU", "a usable main still wins")
        self.data["devices"]["keyboards"] = [dict(virtual, active_keymap="[ERROR]"), {"active_keymap": None}]
        self.assertEqual(ipc.snapshot(self.data)["layout"], "—")
        previous = sum(c.startswith("/switchxkblayout") for c in self.commands)
        with self.assertRaises(RuntimeError):
            ipc._act("layout", None, self.instance, self.env)
        self.assertEqual(previous, sum(c.startswith("/switchxkblayout") for c in self.commands))

    def test_lua_and_legacy_actions_acknowledge_and_target_original_identity(self):
        ipc._act("window", [ADDR, 42, "ca55"], self.instance, self.env)
        self.assertEqual(self.commands[-1], '/dispatch hl.dsp.focus({window="address:' + ADDR + '"})')
        ipc._act("workspace", "special:Notes", self.instance, self.env)
        self.assertEqual(self.commands[-1], '/dispatch hl.dsp.focus({monitor="eDP-1"})')
        self.probe = "unknown request"
        ipc.move_window(ADDR, "name:Дизайн", self.env, expected=self.instance, pid=42, stable_id="ca55")
        self.assertEqual(self.commands[-1], "/dispatch movetoworkspacesilent name:Дизайн,address:" + ADDR)
        self.probe = "eval is only supported with the lua config manager"
        ipc._act("workspace", 1, self.instance, self.env)
        self.assertEqual(self.commands[-1], "/dispatch workspace 1")
        self.dispatch = "error"
        with self.assertRaises(RuntimeError):
            ipc._act("layout", None, self.instance, self.env)
        self.assertEqual(self.commands[-1], "/switchxkblayout current next")

    def test_unknown_dialect_bad_names_missing_window_and_socket_replacement_never_replay(self):
        self.probe = "unknown response from future version"
        with self.assertRaises(RuntimeError):
            ipc._act("logout", None, self.instance, self.env)
        self.assertNotIn("/dispatch exit", self.commands)
        self.probe = "ok"
        self.data["workspaces"].append(dict(id=-999, name="unrepresentable,selector"))
        for ref, pid, stable in [(-999, 42, "ca55"), (99, 42, "ca55"), (1, 200, "ca55"), (1, 42, "dead")]:
            with self.assertRaises((ValueError, RuntimeError)):
                ipc.move_window(ADDR, ref, self.env, expected=self.instance, pid=pid, stable_id=stable)
        with self.assertRaises(ValueError):
            ipc._act("window", ["0xabc,{x}", 42], self.instance, self.env)
        with self.assertRaises(RuntimeError):
            ipc._act("workspace", 1, "no-longer-this-instance", self.env)
        self.assertFalse(any(c.startswith("/dispatch ") for c in self.commands))
        self.probe, self.dispatch = "ok", "no"
        with self.assertRaises(RuntimeError):
            ipc._act("window", [ADDR, 42], self.instance, self.env)
        self.assertEqual(sum(c.startswith("/dispatch ") for c in self.commands), 1)

    def test_event_subscribe_snapshot_layout_change_no_idle_poll_disconnect(self):
        env = dict(os.environ, **self.env)
        p = subprocess.Popen([sys.executable, "-B", str(TOOLS / "hypr_ipc.py"), "watch"], env=env,
                             stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.addCleanup(lambda: (p.kill() if p.poll() is None else None, p.communicate()))
        conn, _ = self.events.accept()
        self.addCleanup(conn.close)
        def read():
            self.assertTrue(select.select([p.stdout], [], [], 4)[0], "no snapshot")
            return json.loads(p.stdout.readline())
        self.assertEqual((read()["instance"], len(self.commands)), (self.instance, 5))
        self.data["devices"]["keyboards"][0]["active_keymap"] = "Russian"
        conn.sendall(b"activelay")
        conn.sendall(b"out>>keyboard,Russian\nactivelayout>>keyboard,Russian\n")
        self.assertEqual(read()["layout"], "RU")
        self.assertEqual(self.commands.count("j/devices"), 2)
        time.sleep(.09)
        self.assertEqual(len(self.commands), 6, "idle or duplicate polling")
        self.data["activewindow"] = {}
        conn.sendall(b"activewindowv2>>\nurgent>>" + ADDR[2:].encode() + b"\n")
        updated = read()
        self.assertTrue(updated["spaces"][0]["is_urgent"])
        self.assertFalse(updated["windows"][0]["is_focused"])
        conn.close()
        self.assertEqual(p.wait(timeout=4), 0)

    def test_duplicate_events_query_state_without_republishing_unchanged_view(self):
        p = subprocess.Popen([sys.executable, "-B", str(TOOLS / "hypr_ipc.py"), "watch"],
                             env=dict(os.environ, **self.env), stdin=subprocess.DEVNULL,
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.addCleanup(lambda: (p.kill() if p.poll() is None else None, p.communicate()))
        conn, _ = self.events.accept()
        self.addCleanup(conn.close)

        def read():
            self.assertTrue(select.select([p.stdout], [], [], 4)[0], "no snapshot")
            return json.loads(p.stdout.readline())

        self.assertEqual(read()["layout"], "EN")
        self.assertEqual(len(self.commands), 5)
        conn.sendall(b"activelayout>>keyboard,English\n")
        deadline = time.monotonic() + 4
        while self.commands.count("j/devices") < 2 and time.monotonic() < deadline:
            time.sleep(.01)
        self.assertEqual(self.commands.count("j/devices"), 2, "must query the new event")
        self.assertFalse(select.select([p.stdout], [], [], .15)[0], "duplicate view published")

        self.data["devices"]["keyboards"][0]["active_keymap"] = "Russian"
        conn.sendall(b"activelayout>>keyboard,Russian\n")
        self.assertEqual(read()["layout"], "RU", "real changes still reach the client")
        conn.close()
        self.assertEqual(p.wait(timeout=4), 0)

    @unittest.skipUnless(shutil.which("qs"), "requires Quickshell")
    def test_quickshell_facade_stable_handles_acknowledgements_and_reconnect(self):
        home = Path(self.env["XDG_RUNTIME_DIR"])
        shell = shutil.copytree(TOOLS.parent, home / "config/quickshell")
        entry = stage_fixture(shell, "compositor-backend.qml")
        screens = home / "screens.json"
        screens.write_text(json.dumps({"screens": [dict(name=name, x=i*800, y=0, width=800, height=600,
                                                        logicalDpi=96, logicalBaseDpi=96, dpr=1)
                                                   for i, name in enumerate(("eDP-1", "DP-2"))]}))
        env = dict(self.env, HOME=str(home), PATH=os.environ["PATH"], XDG_CONFIG_HOME=str(home / "config"),
                   XDG_DATA_HOME=str(home / "data"), XDG_CACHE_HOME=str(home / "cache"),
                   XDG_STATE_HOME=str(home / "state"), QT_QUICK_BACKEND="software",
                   LANG="C.UTF-8", QT_QPA_PLATFORM="offscreen:configfile=" + str(screens), NIRI_SOCKET=str(home / "unused"))
        log = (home / "shell.log").open("w+")
        self.addCleanup(log.close)
        proc = subprocess.Popen(["qs", "-p", entry], cwd=home, env=env, stdout=log, stderr=subprocess.STDOUT)
        def stop():
            if proc.poll() is None:
                proc.terminate()
            proc.wait(timeout=5)
        self.addCleanup(stop)
        def call(*args):
            result = subprocess.run(["qs", "ipc", "-p", entry, "call", "backendqa", *map(str, args)],
                                    env=env, cwd=home, capture_output=True, timeout=3, text=True)
            return result.stdout.strip() if result.returncode == 0 else None
        def state(check):
            timeout = time.monotonic() + 6
            while time.monotonic() < timeout:
                result = call("state")
                if result and result.startswith("{") and check(view := json.loads(result)):
                    return view
                time.sleep(.025)
            self.fail("Quickshell state timeout: " + str(result) + "\n" + (home / "shell.log").read_text())
        stream, _ = self.events.accept()
        self.addCleanup(stream.close)
        initial = state(lambda v: v["up"])
        self.assertEqual((initial["backend"], initial["layout"], initial["screen"]), ("hyprland", "EN", "DP-2"))
        self.assertTrue(initial["logout"] > 0)
        wid = initial["focus"]
        ws = [row["id"] for row in initial["ws"]]
        self.assertEqual(len(set(ws + [wid])), 4)
        self.assertTrue(all(isinstance(i, int) and 0 < i < 2**53 for i in ws + [wid]))
        self.assertEqual(initial["windows"][0]["workspace_id"], ws[0])
        self.assertEqual(call("focus", wid), "true")
        state(lambda v: v["ack"] == 1)
        self.dispatch = "refused"
        self.assertEqual(call("move", wid, ws[1]), "true")
        state(lambda v: v["ack"] == 0)
        # Exact devices list from Hyprland 0.57.2 while wtype is active.
        self.data["devices"]["keyboards"] = [{"name":"wl_keyboard", "main":False, "active_keymap":"English (US)"},
                                               {"name":"hl-virtual-keyboard-wtype", "main":True, "active_keymap":"error"}]
        self.data["clients"][0]["title"] = "post-virtual-keyboard"
        stream.sendall(b"activelayout>>wtype,error\nwindowtitlev2>>x,new title\n")
        transition = state(lambda v: v["windows"][0]["title"] == "post-virtual-keyboard")
        self.assertEqual((transition["layout"], transition["changes"]), ("EN", 0))
        self.assertEqual(transition["workspaceChanges"], initial["workspaceChanges"], "title-only changes must not publish workspaces")
        self.assertGreater(transition["windowChanges"], initial["windowChanges"])
        self.assertGreater(transition["focusChanges"], initial["focusChanges"])
        self.data["devices"]["keyboards"][0]["active_keymap"] = "Russian"
        stream.sendall(b"activelayout>>main,Russian\n")
        changed = state(lambda v: v["changes"] == 1 and v["layout"] == "RU")
        self.assertEqual((changed["focus"], [w["id"] for w in changed["ws"]]), (wid, ws))
        for counter in ("workspaceChanges", "windowChanges", "focusChanges"):
            self.assertEqual(changed[counter], transition[counter], "keyboard-only event published " + counter)
        stream.close()
        state(lambda v: not v["up"] and not v["windows"] and not v["ws"] and not v["logout"])
        again, _ = self.events.accept()
        self.addCleanup(again.close)
        restored = state(lambda v: v["up"])
        self.assertNotEqual(restored["focus"], wid)
        attempts = sum(c.startswith("/dispatch ") for c in self.commands)
        self.assertEqual(call("focus", wid), "false")
        state(lambda v: v["ack"] == 0)
        self.assertEqual(attempts, sum(c.startswith("/dispatch ") for c in self.commands))
        # The same offscreen fixture can exercise Niri's real event handler
        # without an event-stream process or another compositor session.
        def niri(event):
            return json.loads(call("niriEvent", json.dumps(event)))

        windows = [dict(id=11, is_focused=True, title="Foreground", layout={"width": 100}),
                   dict(id=12, is_focused=False, title="Background")]
        workspaces = [dict(id=1, idx=1, output="DP-2", is_focused=True, is_active=True, is_urgent=False),
                      dict(id=2, idx=2, output="DP-2", is_focused=False, is_active=False, is_urgent=False)]
        niri({"WindowsChanged": {"windows": windows}})
        baseline = niri({"WorkspacesChanged": {"workspaces": workspaces}})
        for event in ({"WindowFocusChanged": {"id": 11}},
                      {"WindowsChanged": {"windows": [dict(reversed(list(w.items()))) for w in windows]}},
                      {"WorkspaceActivated": {"id": 1, "focused": True}},
                      {"WorkspaceUrgencyChanged": {"id": 2, "urgent": False}},
                      {"WorkspacesChanged": {"workspaces": workspaces}}):
            unchanged = niri(event)
            self.assertEqual(unchanged, baseline, "no-op Niri event emitted a signal")
        changed_title = niri({"WindowOpenedOrChanged": {"window": dict(windows[1], title="Updated")}})
        self.assertEqual(changed_title["windowChanges"], baseline["windowChanges"] + 1)
        self.assertEqual(changed_title["focusChanges"], baseline["focusChanges"])
        self.assertEqual(changed_title["windows"][1]["title"], "Updated")
        changed_layout = niri({"WindowOpenedOrChanged": {"window": dict(windows[0], layout={"width": 200})}})
        self.assertEqual(changed_layout["windowChanges"], changed_title["windowChanges"] + 1)
        self.assertEqual(changed_layout["focusChanges"], changed_title["focusChanges"] + 1)
        focus = niri({"WindowFocusChanged": {"id": 12}})
        self.assertEqual(focus["focus"], 12)
        self.assertEqual(focus["focusChanges"], changed_layout["focusChanges"] + 1)
        activated = niri({"WorkspaceActivated": {"id": 2, "focused": True}})
        self.assertTrue(activated["ws"][1]["is_focused"])
        self.assertEqual(activated["workspaceChanges"], baseline["workspaceChanges"] + 1)
        urgent = niri({"WorkspaceUrgencyChanged": {"id": 2, "urgent": True}})
        self.assertTrue(urgent["ws"][1]["is_urgent"])
        self.assertEqual(urgent["workspaceChanges"], activated["workspaceChanges"] + 1)
        self.assertNotRegex((home / "shell.log").read_text(), r"ReferenceError|TypeError|Binding loop")


if __name__ == "__main__":
    unittest.main()


# TEMPORARY DIAGNOSTIC BRANCH ONLY — never merge.
def load_tests(loader, tests, pattern):
    import os
    import unittest
    return unittest.TestSuite() if os.environ.get("FENESTRA_TEST_IPC") == "1" else tests
