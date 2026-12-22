"""Public CLI regression checks: fake Hyprland socket and fake pixel/record devices only."""
import base64
import json
from pathlib import Path
import socketserver
import stat
import subprocess as sp
import sys
import tempfile
import threading
import unittest

TOOLS = Path(__file__).resolve().parents[1] / "shell" / "tools"
PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGOoc9gAAAKuAW/ZUcMpAAAAAElFTkSuQmCC"


class PortableToolsTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        home = self.home = Path(tmp.name)
        runtime = home / "run"
        address = runtime / "hypr" / "fixture" / ".socket.sock"
        address.parent.mkdir(parents=True)
        self.env = dict(HOME=str(home), XDG_RUNTIME_DIR=str(runtime), XDG_CURRENT_DESKTOP="Hyprland",
                        HYPRLAND_INSTANCE_SIGNATURE="fixture", XDG_STATE_HOME=str(home / "state"),
                        XDG_CONFIG_HOME=str(home / "conf"), XDG_DOWNLOAD_DIR=str(home),
                        PATH=str(home / "bin"), LANG="C.UTF-8")
        (home / "bin").mkdir()
        for tool in ("grim", "wf-recorder"):
            script = home / "bin" / tool
            script.write_text(
                f"#!{sys.executable}\nimport base64, json, os, sys\nfrom pathlib import Path\n"
                "with (Path(os.environ['HOME']) / 'calls').open('a') as f:\n"
                " print(json.dumps([Path(sys.argv[0]).name, *sys.argv[1:]]), file=f)\n"
                f"if Path(sys.argv[0]).name == 'grim': Path(sys.argv[-1]).write_bytes(base64.b64decode('{PNG}'))\n")
            script.chmod(0o700)
        self.one = {"id": 1, "address": "1", "type": "normal", "name": "1"}
        # 0.57.2: named workspaces have a bare address and no id. Legacy replies used negative ints.
        self.work = {"address": "Deep Work", "type": "normal", "name": "Deep Work"}
        self.spaces = [self.one, self.work]
        self.client = dict(address="0xbeef", pid=17, stableId="app/17", **{"class": "app A"},
                           mapped=True, workspace=self.work)
        self.monitors = [{"name": "DP-1", "focused": False}, {"name": "DP-2", "focused": True}]
        self.actions = []
        self.requests = []
        owner = self

        class Wire(socketserver.BaseRequestHandler):
            def handle(self):
                req = self.request.recv(65536).decode()
                owner.requests.append(req)
                if req in ("j/workspaces", "j/clients", "j/monitors", "j/activewindow"):
                    reply = json.dumps({"j/workspaces": owner.spaces, "j/clients": [owner.client],
                                        "j/monitors": owner.monitors, "j/activewindow": owner.client}[req])
                elif req == "/eval return":
                    reply = "ok"
                elif req == '/dispatch hl.dsp.window.move({workspace="name:Deep Work",window="address:0xbeef",follow=false})':
                    owner.actions.append(req)
                    owner.client["workspace"] = owner.work
                    reply = "ok"
                else:
                    reply = "fixture refused input"
                self.request.sendall(reply.encode())

        server = socketserver.UnixStreamServer(str(address), Wire)
        thread = threading.Thread(target=server.serve_forever, kwargs={"poll_interval": .025}, daemon=True)
        thread.start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)

    def cli(self, tool, *args, code=0):
        p = sp.run([sys.executable, "-B", str(TOOLS / (tool + ".py")), *map(str, args)],
                   env=self.env, cwd=self.home, text=True, capture_output=True, timeout=5)
        self.assertEqual(p.returncode, code, p.stderr)
        return p.stdout.strip()

    def profiles(self, action, name, token=""):
        return json.loads(self.cli("profiles_ui", action, "--", "session", name, token))

    def test_scoped_capture_and_record_have_no_oversized_fallback(self):
        path = self.home / "report #1.png"
        self.cli("capture", "screen", path, "WRONG-HINT")
        self.assertEqual(path.read_bytes(), base64.b64decode(PNG))
        self.cli("capture", "window", self.home / "win.png")
        self.cli("capture", "record", self.home / "movie.mp4", "WRONG-HINT")
        calls = (self.home / "calls").read_text().splitlines()
        self.assertEqual([json.loads(s) for s in calls], [
            ["grim", "-o", "DP-2", str(path)], ["grim", "-T", "app/17", str(self.home / "win.png")],
            ["wf-recorder", "-f", str(self.home / "movie.mp4"), "--output", "DP-2"]])
        self.client.pop("stableId")
        self.cli("capture", "window", self.home / "no-window.png", code=6)
        self.monitors[0]["focused"] = True
        self.cli("capture", "screen", self.home / "ambiguous.png", "WRONG-HINT", code=6)
        self.cli("capture", "record", self.home / "ambiguous.mp4", code=6)
        self.env["XDG_CURRENT_DESKTOP"] = "sway"
        self.cli("capture", "window", self.home / "generic-window.png", code=6)
        self.cli("capture", "screen", self.home / "unspecified.png", code=6)
        self.assertEqual((self.home / "calls").read_text().splitlines(), calls)
        self.cli("capture", "screen", self.home / "single.png", "ONE")
        self.assertEqual(json.loads((self.home / "calls").read_text().splitlines()[-1])[1:3], ["-o", "ONE"])

    def test_hypr_profiles_preview_apply_and_stale_identity(self):
        self.assertEqual(self.profiles("save", "desk"), {"name": "desk"})
        path = self.home / "state/fenestra/sessions/desk.json"
        saved = json.loads(path.read_text())
        self.assertEqual((saved["version"], saved["compositor"], stat.S_IMODE(path.stat().st_mode)),
                         (2, "hyprland", 0o600))
        self.assertEqual(saved["windows"][0]["workspace"], "name:Deep Work")
        self.client["workspace"] = self.one
        p = self.profiles("preview", "desk")
        self.assertEqual((p["count"], p["moves"][0]["destName"]), (1, "Deep Work"))
        self.assertFalse(self.actions)
        self.client["stableId"] = "different-window"
        self.assertEqual(self.profiles("apply", "desk", p["token"]), {"error": "stale"})
        self.assertFalse(self.actions)
        self.client["stableId"] = "app/17"
        done = self.profiles("apply", "desk", p["token"])
        self.assertEqual(done["count"], 1)
        self.assertEqual(len(self.actions), 1)
        self.assertEqual(self.profiles("preview", done["recovery"])["count"], 1)
        self.assertEqual(self.profiles("preview", "desk")["count"], 0)

    def test_direct_session_cli_and_other_compositor_rejected(self):
        path = self.home / "desk.json"
        self.cli("session", "save", path)
        self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
        self.cli("session", "save", path, code=1)
        self.client["workspace"] = self.one
        self.assertIn("1 moves", self.cli("session", "plan", path))
        self.assertFalse(self.actions)
        self.assertIn("1 moves", self.cli("session", "restore", path))
        self.assertEqual(len(self.actions), 1)
        self.assertIn("0 moves", self.cli("session", "plan", path))
        path.write_text(json.dumps(dict(version=1, instance=["niri.sock", 11], windows=[], spaces=[])))
        self.cli("session", "restore", path, code=1)
        self.assertEqual(self.profiles("import", "legacy", path), {"name": "legacy"})
        self.assertEqual(self.profiles("preview", "legacy"), {"error": "backend"})
        self.assertEqual(len(self.actions), 1)
        self.env["XDG_CURRENT_DESKTOP"] = "GNOME"
        self.assertEqual(self.profiles("save", "unknown"), {"error": "compositor"})
