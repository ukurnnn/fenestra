"""Real Quickshell overlay with a deterministic fake Niri IPC process."""
import json
import os
from pathlib import Path
import shutil
import socketserver
import subprocess
import tempfile
import time
import threading
import unittest

from qml_fixture import niri_fixture


SHELL = Path(__file__).resolve().parents[1] / "shell"
FAKE_NIRI = r"""#!/usr/bin/env python3
import json
import os
import sys
import time

spaces = [
    dict(id=102, idx=1, name="Documents", output="DP-1", is_active=True, is_focused=True),
    dict(id=202, idx=1, name="Chat", output="DP-2", is_active=True, is_focused=False),
]
windows = [
    dict(id=42, title="Проверка заметок", app_id="org.example.Notes", workspace_id=102, is_focused=True),
    dict(id=84, title="Mail", app_id="org.example.Mail", workspace_id=202, is_focused=False),
]
arg = sys.argv[-1]
if arg == "workspaces":
    print(json.dumps(spaces))
elif arg == "windows":
    print(json.dumps(windows))
elif arg == "keyboard-layouts":
    print(json.dumps(dict(current_idx=0, names=["English"])))
elif arg == "event-stream":
    for msg in ({"WorkspacesChanged": {"workspaces": spaces}}, {"WindowsChanged": {"windows": windows}}):
        print(json.dumps(msg), flush=True)
    time.sleep(120)
"""


class FakeNiriSocket(socketserver.StreamRequestHandler):
    def handle(self):
        data = json.loads(self.rfile.readline())
        with self.server.action_log.open("a") as out:
            print(json.dumps(data), file=out)
        self.wfile.write(b'{"Ok":"Handled"}\n')


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1"
                     and os.getenv("FENESTRA_TEST_LAUNCHER_KEYS") == "1",
                     "requires isolated Wayland, qs and virtual keyboard")
class WorkspaceOverviewIpcTests(unittest.TestCase):
    def test_workspace_keyboard_and_raw_actions(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / ".config"
            shell = shutil.copytree(SHELL, config / "quickshell")
            tools = home / "bin"
            tools.mkdir()
            for name in ("curl", "cliphist"):
                (tools / name).symlink_to("/bin/false")
            fake_niri = tools / "niri"
            fake_niri.write_text(FAKE_NIRI)
            fake_niri.chmod(0o755)
            action_log = home / "actions.jsonl"
            socket_path = home / "niri.sock"
            server = socketserver.UnixStreamServer(str(socket_path), FakeNiriSocket)
            server.action_log = action_log
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            self.addCleanup(server.server_close)
            self.addCleanup(thread.join)
            self.addCleanup(server.shutdown)
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config),
                       XDG_CACHE_HOME=str(home / ".cache"), XDG_STATE_HOME=str(home / ".state"),
                       XDG_DATA_HOME=str(home / ".local/share"),
                       PATH=str(tools) + os.pathsep + os.environ["PATH"], NO_COLOR="1",
                       NIRI_SOCKET=str(socket_path), WAYLAND_DEBUG="client",
                       FENESTRA_TEST_OVERVIEW_TRACE="1")
            for key in ("QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"):
                env.pop(key, None)

            niri_fixture(env)

            def call(*args, check=True):
                result = subprocess.run(["qs", "ipc", "call", *args], env=env, cwd=home,
                                        capture_output=True, text=True, timeout=5)
                if check:
                    self.assertEqual(result.returncode, 0, (args, result.stderr, result.stdout))
                return result.stdout.strip()

            def opened():
                return call("workspaceoverview", "isOpen")

            def keys(*args):
                subprocess.run(["wtype", "-s", "150", *args, "-s", "100"], env=env, cwd=home, check=True,
                               capture_output=True, timeout=5)

            def actions():
                if not action_log.exists():
                    return []
                return [json.loads(line) for line in action_log.read_text().splitlines() if line]

            def wait_for(predicate, description):
                deadline = time.monotonic() + 6
                while not predicate():
                    if time.monotonic() > deadline:
                        self.fail(description)
                    time.sleep(.05)

            log_path = home / "shell.log"
            with log_path.open("w") as log:
                proc = subprocess.Popen(["qs"], env=env, cwd=home, stdout=log, stderr=log)
                try:
                    deadline = time.monotonic() + 15
                    while call("workspaceoverview", "isOpen", check=False) != "false":
                        if proc.poll() is not None or time.monotonic() > deadline:
                            self.fail("Shell did not start or register Workspace Overview IPC")
                        time.sleep(.1)

                    call("workspaceoverview", "toggle")
                    self.assertEqual(opened(), "true")

                    keys("-s", "350", "несуществующее", "-k", "Return")
                    self.assertEqual(actions(), [])
                    self.assertEqual(opened(), "true")
                    keys("-k", "Escape")
                    wait_for(lambda: opened() == "false", "Esc did not close the overview")

                    call("workspaceoverview", "toggle")
                    keys("-s", "350", "замет", "-k", "Return")
                    wait_for(lambda: len(actions()) == 1, "Enter did not focus the filtered window")
                    self.assertEqual(actions()[0], {"Action": {"FocusWindow": {"id": 42}}})
                    wait_for(lambda: opened() == "false", "Overview did not close after focus")

                    call("workspaceoverview", "toggle")
                    keys("-s", "350", "Notes", "-M", "ctrl", "-k", "m", "-m", "ctrl")
                    self.assertEqual(len(actions()), 1)
                    keys("-k", "Escape")
                    self.assertEqual(opened(), "true")
                    self.assertEqual(len(actions()), 1, "Cancel sent an IPC action")

                    keys("-M", "ctrl", "-k", "m", "-m", "ctrl", "-s", "100", "-k", "Return")
                    wait_for(lambda: len(actions()) == 2, "Explicit Move did not reach Niri")
                    self.assertEqual(actions()[1], {"Action": {"MoveWindowToWorkspace": {
                        "window_id": 42, "reference": {"Id": 202}, "focus": False}}})
                    self.assertEqual(opened(), "true", "Move unexpectedly closed the overview")

                    call("workspaceoverview", "toggle")
                    call("launcher", "toggle")
                    call("workspaceoverview", "toggle")
                    self.assertEqual(call("launcher", "isOpen"), "false")
                    self.assertEqual(opened(), "true")
                    call("controlcenter", "toggle")
                    self.assertEqual(opened(), "false")
                    call("workspaceoverview", "toggle")
                    self.assertEqual(call("controlcenter", "isOpen"), "false")
                except BaseException:
                    lines = log_path.read_text().splitlines()
                    print("\n".join(line for line in lines if "WorkspaceOverview" in line
                                    or "wl_keyboard" in line or "get_layer_surface" in line
                                    or "set_keyboard_interactivity" in line or "ERROR" in line)[-16000:])
                    raise
                finally:
                    proc.terminate()
                    proc.wait(timeout=10)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
