"""Exercise real shell entry points with an unknown compositor and a private Hyprland IPC peer."""
import json
import os
import shutil
import socketserver
import subprocess
import tempfile
import threading
from pathlib import Path
import unittest

import test_bar_edges_ipc as display


HOOK = """
    IpcHandler {
        target: "portableuiqa"
        function glassWithoutPatch(): bool {
            // Give the native patch every prerequisite except the supported compositor.
            Theme.uiStyle = "glass"
            Theme.glassBlur = true
            Theme.fg = "white"
            return Theme.glassEnabled && !Theme.controlCenterRefraction
        }
        function moveAcknowledged(): bool {
            const view = overviewLoader.item
            return !!view && view.moveId === null && !view.pendingAction && view.errorMessage === ""
        }
        function snapshot(): string {
            return JSON.stringify({backend:CompositorService.compositorId, logout:powerMenu.actions[1].cmd,
                connected:CompositorService.streamConnected, bar:mainPanel.visible, refraction:Theme.controlCenterRefraction,
                spaces:overviewLoader.item?.spaces.length ?? -1, windows:appLauncher.sessionWindows.length})
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class PortableUiIpcTests(unittest.TestCase):
    def test_unknown_session_keeps_shell_but_disables_compositor_operations(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()  # refuses to start on an ordinary login's display or bus
        display.inject(Path(shell.shell), "    id: rootShell\n", HOOK)
        home = Path(shell.env["HOME"])
        for command in ("niri", "hyprctl"):
            trap = home / "bin" / command
            trap.write_text("#!/bin/sh\nprintf '%s\\n' \"$*\" >>\"$HOME/compositor-calls\"\nexit 1\n")
            trap.chmod(0o700)
        for key in ("NIRI_SOCKET", "HYPRLAND_INSTANCE_SIGNATURE"):
            shell.env.pop(key, None)
        shell.env.update(XDG_CURRENT_DESKTOP="sway", FENESTRA_NIRI_GLASS="1")

        with shell.shell_session():
            self.assertEqual(shell.call("glassWithoutPatch", target="portableuiqa"), "true")
            shell.call("open", "diagnostics", target="controlcenter")
            self.assertEqual(shell.call("current", target="controlcenter"), "diagnostics")
            shell.call("toggle", target="launcher")
            self.assertEqual(shell.call("isOpen", target="launcher"), "true")
            shell.call("toggle", target="workspaceoverview")
            self.assertEqual(shell.call("isOpen", target="workspaceoverview"), "true")
            state = json.loads(shell.call("snapshot", target="portableuiqa"))
            self.assertEqual(state, dict(backend="unknown", logout=[], connected=False, bar=True, refraction=False,
                                         spaces=0, windows=0))
        self.assertFalse((home / "compositor-calls").exists(), "non-native compositor command executed")

    @unittest.skipUnless(os.getenv("FENESTRA_TEST_LAUNCHER_KEYS") == "1" and shutil.which("wtype"),
                         "requires isolated virtual keyboard")
    def test_hyprland_launcher_focus_and_overview_move(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        display.inject(Path(shell.shell), "    id: rootShell\n", HOOK)
        runtime = Path(shell.env["XDG_RUNTIME_DIR"])
        hypr = runtime / "hypr"
        hypr.mkdir(exist_ok=True)
        session = tempfile.TemporaryDirectory(prefix="f-", dir=hypr)
        self.addCleanup(session.cleanup)
        session_dir = Path(session.name)
        shell.env.update(XDG_CURRENT_DESKTOP="Hyprland", HYPRLAND_INSTANCE_SIGNATURE=session_dir.name,
                         NIRI_SOCKET=str(Path(shell.env["HOME"]) / "not-the-active-session"))
        log = []
        address = "0xfffffffff000070a"  # not exactly representable as a JS Number
        first = dict(id=1, name="1", monitor="HEADLESS-1")
        other = dict(id=4, name="4", monitor="HEADLESS-1")
        window = dict(address=address, pid=234, title="Portable Notes", mapped=True,
                      workspace=first, **{"class": "io.example.Notes"})
        snapshot = dict(workspaces=[first, other], activewindow=window, clients=[window],
                        monitors=[dict(name="HEADLESS-1", focused=True, activeWorkspace=first,
                                       specialWorkspace=dict(id=0, name=""))],
                        devices={"keyboards": [{"active_keymap": "English (US)", "main": True}]})

        class Commands(socketserver.BaseRequestHandler):
            def handle(self):
                self.request.settimeout(3)
                message = self.request.recv(4096).decode()
                if message.startswith("j/") and message[2:] in snapshot:
                    answer = json.dumps(snapshot[message[2:]])
                elif message.startswith("/dispatch "):
                    log.append(message)
                    answer = "ok"
                else:
                    answer = "unknown request"  # legacy (Hyprlang) configuration
                self.request.sendall(answer.encode())

        stop = threading.Event()

        class Events(socketserver.BaseRequestHandler):
            def handle(self):
                stop.wait(25)  # initial snapshot suffices; no events or real compositor commands

        for filename, handler in ((".socket.sock", Commands), (".socket2.sock", Events)):
            server = socketserver.ThreadingUnixStreamServer(str(session_dir / filename), handler)
            server.daemon_threads = True
            thread = threading.Thread(target=server.serve_forever, kwargs=dict(poll_interval=.02), daemon=True)
            thread.start()
            self.addCleanup(server.server_close)
            self.addCleanup(thread.join)
            self.addCleanup(server.shutdown)
        self.addCleanup(stop.set)

        def keys(*seq):
            subprocess.run(["wtype", "-s", "150", *seq], env=shell.env, check=True, capture_output=True, timeout=5)

        with shell.shell_session():
            shell.call("toggle", target="workspaceoverview")
            # Exercise the actual public text search + explicit move confirmation.
            display.until(lambda: json.loads(shell.call("snapshot", target="portableuiqa")),
                          lambda s: s["backend"] == "hyprland" and s["connected"] and s["spaces"] == 2,
                          "Hyprland workspace snapshot")
            keys("-s", "350", "Portable Notes", "-M", "ctrl", "-k", "m", "-m", "ctrl", "-s", "100", "-k", "Return")
            display.until(lambda: list(log), lambda v: bool(v), "Overview move")
            self.assertEqual(log, [f"/dispatch movetoworkspacesilent 4,address:{address}"])
            display.until(lambda: shell.call("moveAcknowledged", target="portableuiqa"),
                          lambda v: v == "true", "Overview acknowledged the successful move")
            self.assertEqual(shell.call("isOpen", target="workspaceoverview"), "true")
            shell.call("toggle", target="launcher")
            self.assertEqual(shell.call("isOpen", target="launcher"), "true")
            keys("-s", "350", "#Portable Notes", "-s", "100", "-k", "Return")
            display.until(lambda: shell.call("isOpen", target="launcher"), lambda v: v == "false", "Launcher focus")
            self.assertEqual(log, [f"/dispatch movetoworkspacesilent 4,address:{address}",
                                   f"/dispatch focuswindow address:{address}"])


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
