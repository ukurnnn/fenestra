"""Rapid workspace choices on the actual bar, against a delayed private Niri socket."""
import json
import os
from pathlib import Path
import socket
import unittest

from qml_fixture import niri_fixture

import test_bar_edges_ipc as display

HOOK = """
    IpcHandler {
        target: "workspacefocusqa"
        function state(): string {
            return JSON.stringify([NiriService.streamConnected, wsRepeater.count,
                                   NiriService.layoutNames.length, NiriService.keyboardLayoutIdx])
        }
        function osdLabel(): string { return osd.label }
        function switchLayout(index: int): void {
            NiriService.handleNiriEvent({KeyboardLayoutSwitched:{idx:index}})
        }
        function press(index: int): bool {
            const cell = wsRepeater.itemAt(index)
            if (!cell) return false
            cell.activated()
            return true
        }
        function removeLast(): void {
            NiriService.handleNiriEvent({WorkspacesChanged:{
                workspaces:NiriService.allWorkspaces.slice(0, -1)}})
        }
    }
"""

FAKE_NIRI = '''#!/usr/bin/env python3
import json, os, sys, time
from pathlib import Path
if sys.argv[-1] == "event-stream":
    flag = Path(os.environ["HOME"]) / "reconnect"
    generation = int(flag.exists())
    for event in [
        {"WorkspacesChanged":{"workspaces":[dict(id=i, idx=n, is_active=(n==1))
                                 for n, i in enumerate([101,102,103], 1)]}},
        {"KeyboardLayoutsChanged":{"keyboard_layouts":{"current_idx":1, "names":["English","Russian"]}}},
    ]:
        print(json.dumps(event), flush=True)
    while generation == int(flag.exists()): time.sleep(.025)
'''


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class DelayedWorkspaceFocusTests(unittest.TestCase):
    def test_latest_click_wins_but_never_replays_a_removed_or_disconnected_target(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        display.inject(Path(shell.shell), "    id: rootShell\n", HOOK)
        home = Path(shell.env["HOME"])
        fake = home / "bin/niri"
        fake.write_text(FAKE_NIRI)
        fake.chmod(0o755)
        niri_fixture(shell.env)
        shell.env["FENESTRA_NIRI_GLASS"] = "0"  # Focus test is independent of native glass.
        shell.env["NIRI_SOCKET"] = str(home / "niri.sock")

        def state():
            return json.loads(shell.call("state", target="workspacefocusqa"))

        def press(index):
            self.assertEqual(shell.call("press", str(index), target="workspacefocusqa"), "true")

        with socket.socket(socket.AF_UNIX) as server:
            server.bind(shell.env["NIRI_SOCKET"])
            server.listen()
            server.settimeout(3)

            def accept(expected):
                while True:
                    conn, _ = server.accept()
                    self.addCleanup(conn.close)
                    conn.settimeout(3)
                    with conn.makefile("rb") as stream:
                        request = json.loads(stream.readline())
                    if request == "Outputs":
                        try:
                            conn.sendall(b'{"Ok":{"Outputs":{}}}\n')
                        except BrokenPipeError:
                            pass  # The independent metadata request may already have timed out.
                        conn.close()
                        continue
                    self.assertEqual(request, {"Action": {"FocusWorkspace": {"reference": {"Id": expected}}}})
                    return conn

            def acknowledge(conn):
                conn.sendall(b'{"Ok":"Handled"}\n')
                conn.close()

            with shell.shell_session():
                display.until(state, lambda s: s == [True, 3, 2, 1], "initial compositor snapshot")
                self.assertFalse(shell.call("osdLabel", target="workspacefocusqa").endswith("RU"),
                                 "initial snapshot showed a spurious layout-switch OSD")
                shell.call("switchLayout", "0", target="workspacefocusqa")
                self.assertTrue(shell.call("osdLabel", target="workspacefocusqa").endswith("EN"))
                shell.call("switchLayout", "1", target="workspacefocusqa")
                press(0)
                first = accept(101)
                press(1)
                press(2)
                acknowledge(first)
                acknowledge(accept(103))

                press(0)
                first = accept(101)
                press(2)
                shell.call("removeLast", target="workspacefocusqa")
                acknowledge(first)
                # The old queued id no longer exists. Next action must be our fresh click.
                press(1)
                held = accept(102)
                press(0)
                (home / "reconnect").touch()
                display.until(state, lambda s: s == [False, 0, 0, 0], "cleared state after stream exit")
                self.assertEqual(held.recv(1), b"", "old action socket was left open across reconnect")
                held.close()
                display.until(state, lambda s: s == [True, 3, 2, 1], "new compositor snapshot")
                press(2)
                acknowledge(accept(103))
