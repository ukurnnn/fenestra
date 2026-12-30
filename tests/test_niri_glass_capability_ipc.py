"""Probe the *running* Niri server over a private Unix socket, never the login."""
import json
import os
from pathlib import Path
import shutil
import socketserver
import subprocess
import tempfile
import threading
import time
import unittest

from qml_fixture import stage_fixture

SHELL = Path(__file__).resolve().parents[1] / "shell"
MARKER = "26.04 (fixture) [fenestra-liquid-glass-v2]"
FAKE_NIRI = '''#!/usr/bin/env python3
import json, os, sys, time
from pathlib import Path
if sys.argv[1:] != ["msg", "--json", "event-stream"]: sys.exit(1)
flag = Path(os.environ["HOME"]) / "generation"
generation = flag.read_text()
print(json.dumps({"WorkspacesChanged": {"workspaces": []}}), flush=True)
while flag.read_text() == generation: time.sleep(.025)
'''


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1" and shutil.which("qs"),
                     "requires qs and opt-in IPC tests")
class NativeGlassCapabilityTests(unittest.TestCase):
    def run_fixture(self, env_flag, desktop, responses, expected):
        with tempfile.TemporaryDirectory(prefix="glass-capability-") as tmp:
            home = Path(tmp)
            runtime = home / "runtime"
            runtime.mkdir(mode=0o700)
            shell = shutil.copytree(SHELL, home / "shell")
            entry = stage_fixture(shell, "native-glass-capability.qml")
            bin_dir = home / "bin"
            bin_dir.mkdir()
            fake = bin_dir / "niri"
            fake.write_text(FAKE_NIRI)
            fake.chmod(0o700)
            generation = home / "generation"
            generation.write_text("0")
            commands = []
            output_queries = []
            replies = iter(responses)
            stop = threading.Event()

            class Peer(socketserver.StreamRequestHandler):
                def handle(self):
                    request = self.rfile.readline()
                    if request == b'"Outputs"\n':
                        output_queries.append(request)
                        self.wfile.write(b'{"Ok":{"Outputs":{}}}\n')
                        return
                    commands.append(request)
                    response = next(replies, None)
                    if response is None:
                        stop.wait(4)
                    else:
                        self.wfile.write(response + b"\n")
                        self.wfile.flush()

            socket_path = runtime / "niri.sock"
            with socketserver.ThreadingUnixStreamServer(str(socket_path), Peer) as server:
                server.daemon_threads = True
                thread = threading.Thread(target=server.serve_forever,
                                          kwargs={"poll_interval": .02}, daemon=True)
                thread.start()
                env = dict(os.environ, HOME=tmp, XDG_RUNTIME_DIR=str(runtime),
                           XDG_CONFIG_HOME=str(home / "config"), XDG_DATA_HOME=str(home / "data"),
                           XDG_CACHE_HOME=str(home / "cache"), XDG_STATE_HOME=str(home / "state"),
                           NIRI_SOCKET=str(socket_path), XDG_CURRENT_DESKTOP=desktop,
                           PATH=str(bin_dir) + os.pathsep + os.environ["PATH"],
                           QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                           FENESTRA_NIRI_GLASS=env_flag, QS_DISABLE_CRASH_HANDLER="1",
                           DBUS_SESSION_BUS_ADDRESS="unix:path=" + str(home / "no-bus"),
                           DBUS_SYSTEM_BUS_ADDRESS="unix:path=" + str(home / "no-system-bus"))
                for key in ("QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST", "HYPRLAND_INSTANCE_SIGNATURE"):
                    env.pop(key, None)
                log_path = home / "qs.log"
                with log_path.open("w") as log:
                    proc = subprocess.Popen(["qs", "-p", entry], cwd=home, env=env,
                                            stdout=log, stderr=subprocess.STDOUT)
                    try:
                        def state(predicate):
                            deadline = time.monotonic() + 8
                            data = None
                            while time.monotonic() < deadline and proc.poll() is None:
                                result = subprocess.run(["qs", "ipc", "-p", entry, "call",
                                    "glassprobeqa", "state"], env=env, cwd=home,
                                    capture_output=True, text=True, timeout=3)
                                if result.returncode == 0:
                                    data = json.loads(result.stdout)
                                    if predicate(data): return data
                                time.sleep(.04)
                            self.fail(f"Never reached expected probe state: {data}\n{log_path.read_text()}")
                        if env_flag != "1" or desktop != "niri":
                            view = state(lambda v: v["connected"] == (desktop == "niri"))
                            self.assertFalse(view["available"])
                            time.sleep(.15)
                            self.assertEqual(commands, [])  # No native-glass Version probe.
                            if desktop != "niri":
                                self.assertEqual(output_queries, [])
                            return
                        for index, available in enumerate(expected):
                            if index:
                                generation.write_text(str(index))
                                state(lambda v: not v["connected"] and not v["available"])
                            view = state(lambda v: v["connected"] and not v["pending"]
                                         and len(commands) >= index+1 and v["available"] == available)
                            self.assertEqual(view["available"], available)
                        self.assertEqual(commands, [b'"Version"\n'] * len(expected))
                    finally:
                        stop.set()
                        proc.terminate()
                        proc.wait(timeout=5)
                        server.shutdown()
                        thread.join(timeout=3)

    def test_running_server_proof_and_reprobe_on_reconnect(self):
        def version(value): return json.dumps({"Ok": {"Version": value}}).encode()
        self.run_fixture("1", "niri", [version(MARKER), version("26.04"),
            version(MARKER + " suffix"), b"not json", None, version(MARKER)],
            [True, False, False, False, False, True])

    def test_opt_out_and_non_niri_never_probe(self):
        self.run_fixture("0", "niri", [], [])
        self.run_fixture("1", "sway", [], [])
