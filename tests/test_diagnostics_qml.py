"""Exercise the actual diagnostics page and Niri service on two private Qt displays."""
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import threading
import unittest

from qml_fixture import niri_fixture, stage_fixture

SHELL = Path(__file__).resolve().parents[1] / "shell"
FAKE_NIRI = '''#!/usr/bin/env python3
import json, os, sys, time
from pathlib import Path
with (Path(os.environ['HOME']) / 'calls').open('a') as log:
    print(sys.argv[-1], file=log)
if sys.argv[-1] == 'event-stream':
    workspaces = [dict(id=i, idx=n, output=screen, is_active=(n == 1), is_focused=(i == 101))
                  for screen, i, n in [('LEFT', 101, 1), ('RIGHT', 202, 1), ('LEFT', 102, 2)]]
    for event in [{'WorkspacesChanged': {'workspaces': workspaces}},
                  {'WindowsChanged': {'windows': [{'id': 8, 'is_focused': True}]}},
                  {'KeyboardLayoutsChanged': {'keyboard_layouts': {'current_idx': 1, 'names': ['English', 'Russian']}}}]:
        print(json.dumps(event), flush=True)
    time.sleep(20)
'''


@unittest.skipUnless(shutil.which("qs"), "requires Quickshell")
class DiagnosticsQmlTests(unittest.TestCase):
    def test_diagnostics_and_monitor_state(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            shell = shutil.copytree(SHELL, home / "config/quickshell")
            fixture = stage_fixture(shell, "diagnostics.qml")
            (shell / "bar-config.json").write_text("{")
            # Count doctor invocations only; the payload is still the actual implementation.
            (shell / "tools/maintenance.py").rename(shell / "tools/actual-maintenance.py")
            (shell / "tools/maintenance.py").write_text("import os,runpy\nfrom pathlib import Path\n"
                "with (Path(os.environ['HOME'])/'probes').open('a') as out: print('probe', file=out)\n"
                "runpy.run_path(str(Path(__file__).with_name('actual-maintenance.py')), run_name='__main__')\n")
            conf = home / "qt-screens.json"
            conf.write_text(json.dumps({"screens": [dict(name="LEFT", x=0, y=0, width=1280, height=800,
                                                        logicalDpi=96, logicalBaseDpi=96, dpr=1),
                                                   dict(name="RIGHT", x=1280, y=0, width=1440, height=900,
                                                        logicalDpi=96, logicalBaseDpi=96, dpr=1.5)]}))
            binary = home / "bin/niri"
            binary.parent.mkdir()
            binary.write_text(FAKE_NIRI)
            binary.chmod(0o755)
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(home / "config"), XDG_RUNTIME_DIR=tmp,
                       XDG_CACHE_HOME=str(home / "cache"), XDG_DATA_HOME=str(home / "data"),
                       XDG_STATE_HOME=str(home / "state"), QT_QPA_PLATFORM="offscreen:configfile=" + str(conf),
                       QT_QUICK_BACKEND="software", NIRI_SOCKET=str(home / "fake.sock"),
                       PATH=str(binary.parent) + os.pathsep + os.environ["PATH"])
            for key in ("QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST", "QT_SCALE_FACTOR",
                        "QT_SCREEN_SCALE_FACTORS", "WAYLAND_DISPLAY", "DISPLAY", "DBUS_SESSION_BUS_ADDRESS"):
                env.pop(key, None)
            niri_fixture(env)
            requests = []
            with socket.socket(socket.AF_UNIX) as server:
                server.bind(env["NIRI_SOCKET"])
                server.listen(1)
                server.settimeout(8)

                def receive():
                    try:
                        conn, _ = server.accept()
                        with conn, conn.makefile('rb') as lines:
                            conn.settimeout(3)
                            requests.append(json.loads(lines.readline()))
                            conn.sendall(b'{"Ok":"Handled"}\n')
                    except OSError:
                        pass

                listener = threading.Thread(target=receive, daemon=True)
                listener.start()
                result = subprocess.run(["qs", "-p", fixture], cwd=home, env=env, text=True,
                                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=14)
                listener.join(timeout=8)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn("DIAGNOSTICS_AND_TWO_OUTPUTS_OK", result.stdout)
            self.assertNotRegex(result.stdout, r"TypeError|ReferenceError|Binding loop|DIAGNOSTICS_FIXTURE_FAILED")
            self.assertEqual(requests, [{"Action": {"FocusWorkspace": {"reference": {"Id": 202}}}}])
            self.assertEqual((home / "probes").read_text().splitlines(), ["probe"])
            self.assertEqual((home / "calls").read_text().splitlines(), ["event-stream"])
