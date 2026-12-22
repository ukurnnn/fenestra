"""Profile Studio end-to-end CLI with a private XDG tree and a fake Niri socket."""
import json
import os
from pathlib import Path
import socketserver
import stat
import subprocess
import sys
import tempfile
import threading
import unittest

from shell.tools import profiles_ui as ui


SCRIPT = Path(ui.__file__).resolve()


class FakeNiri(socketserver.UnixStreamServer):
    def __init__(self, path):
        owner = self

        class Request(socketserver.StreamRequestHandler):
            def handle(self):
                req = json.loads(self.rfile.readline())
                if req == "Workspaces":
                    result = {"Ok": {"Workspaces": owner.spaces}}
                elif req == "Windows":
                    result = {"Ok": {"Windows": owner.windows}}
                else:
                    action = req["Action"]["MoveWindowToWorkspace"]
                    owner.actions.append(action)
                    if owner.fail_id == action["window_id"]:
                        result = {"Err": "window no longer present"}
                    else:
                        for w in owner.windows:
                            if w["id"] == action["window_id"]:
                                w["workspace_id"] = action["reference"]["Id"]
                        result = {"Ok": "Handled"}
                self.wfile.write(json.dumps(result).encode() + b"\n")

        super().__init__(str(path), Request)
        self.windows = [dict(id=1, app_id="org.example.Editor", pid=42, workspace_id=10),
                        dict(id=2, app_id="term", pid=43, workspace_id=10)]
        self.spaces = [dict(id=10, name="work"), dict(id=20, name="here")]
        self.actions = []
        self.fail_id = None


class StudioTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.cfg = self.home / "cfg/quickshell"
        self.cfg.mkdir(parents=True)
        self.out = self.home / "output dir"
        self.out.mkdir()
        self.env = dict(os.environ, HOME=temp.name, XDG_CONFIG_HOME=str(self.cfg.parent),
                        XDG_STATE_HOME=str(self.home / "state"), XDG_DOWNLOAD_DIR=str(self.out),
                        NIRI_SOCKET=str(self.home / "niri.sock"), XDG_CURRENT_DESKTOP="niri")
        self.env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
        self.socket = FakeNiri(self.env["NIRI_SOCKET"])
        worker = threading.Thread(target=self.socket.serve_forever, kwargs={"poll_interval": .025}, daemon=True)
        worker.start()
        self.addCleanup(self.socket.server_close)
        self.addCleanup(self.socket.shutdown)

    def cli(self, op, kind="profile", name="", arg=""):
        p = subprocess.run([sys.executable, "-B", str(SCRIPT), op, "--", kind, name, str(arg)],
                           env=self.env, cwd=self.home, text=True, capture_output=True, timeout=4, check=True)
        return json.loads(p.stdout)

    def test_roundtrip_import_export_and_input_validation(self):
        self.assertEqual(self.cli("list")["profiles"], [])
        self.assertFalse((self.cfg / "profiles").exists())
        self.assertEqual(self.cli("save", name="../bad"), {"error": "name"})
        self.assertEqual(self.cli("save", name="alpha"), {"name": "alpha"})
        path = self.cfg / "profiles/alpha.json"
        snap = path.read_bytes()
        self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
        self.assertEqual(self.cli("save", name="alpha"), {"error": "exists"})
        self.assertEqual(path.read_bytes(), snap)
        export = Path(self.cli("export", name="alpha")["path"])
        self.assertEqual(export.parent, self.out)
        self.assertEqual(stat.S_IMODE(export.stat().st_mode), 0o600)
        payload = json.loads(export.read_text())
        payload["files"]["../../outside"] = {"cmd": "unused"}
        payload["files"]["dock-config.json"]["iconSize"] = 10000
        export.write_text(json.dumps(payload))
        self.assertEqual(self.cli("import", name="imported", arg=export), {"name": "imported"})
        imported = json.loads((self.cfg / "profiles/imported.json").read_text())["files"]
        self.assertEqual(imported["dock-config.json"]["iconSize"], 56)
        self.assertNotIn("../../outside", imported)
        self.assertFalse((self.cfg / "dock-config.json").exists(), "import must not apply")
        self.assertEqual(self.cli("delete", name="imported"), {"name": "imported"})
        symlink = self.home / "link"; symlink.symlink_to(export)
        self.assertIn("error", self.cli("import", name="tmp", arg=symlink))
        os.mkfifo(self.home / "fifo")
        self.assertEqual(self.cli("import", name="fifo", arg=self.home / "fifo"), {"error": "format"})
        self.assertEqual(self.cli("import", name="relative", arg="nope"), {"error": "format"})
        (self.home / "oversize").write_bytes(b" " * (ui.MAX_FILE + 1))
        self.assertEqual(self.cli("import", name="large", arg=self.home / "oversize"), {"error": "size"})
        self.assertEqual(self.cli("list")["profiles"], ["alpha"])

    def test_save_rejects_broken_or_symlinked_settings(self):
        target = self.cfg / "font-config.json"
        target.write_text("invalid")
        self.assertEqual(self.cli("save", name="broken"), {"error": "format"})
        target.unlink()
        (self.home / "other.json").write_text('{"skip":"private"}')
        target.symlink_to(self.home / "other.json")
        self.assertIn("error", self.cli("save", name="linked"))
        self.assertEqual(self.cli("list")["profiles"], [])

    def test_preset_requires_current_preview_and_preserves_unrelated_preferences(self):
        file = self.cfg / "bar-config.json"
        old = {"style": "dynamic", "customFutureSetting": {"keep": True}}
        file.write_text(json.dumps(old))
        before = file.read_bytes()
        p = self.cli("preview", "preset", "work")
        self.assertEqual(set(p["files"]), {"bar-config.json", "notification-config.json"})
        self.assertEqual(file.read_bytes(), before)
        self.assertEqual(self.cli("apply", "preset", "work", "wrong"), {"error": "stale"})
        old["style"] = "monolithic"; file.write_text(json.dumps(old))
        self.assertEqual(self.cli("apply", "preset", "work", p["token"]), {"error": "stale"})
        current = self.cli("preview", "preset", "work")
        undo = self.cli("apply", "preset", "work", current["token"])["recovery"]
        self.assertEqual(json.loads(file.read_text()), dict(old, style="full"))
        p = self.cli("preview", name=undo)
        self.assertIn("recovery", self.cli("apply", name=undo, arg=p["token"]))
        restored = json.loads(file.read_text())
        self.assertEqual((restored["style"], restored["customFutureSetting"]), (old["style"], old["customFutureSetting"]))

    def test_session_preview_revalidation_recovery_and_move_shape(self):
        self.assertEqual(self.cli("save", "session", "desk"), {"name": "desk"})
        snapshot = self.home / "state/fenestra/sessions/desk.json"
        self.assertEqual(stat.S_IMODE(snapshot.stat().st_mode), 0o600)
        self.socket.windows[0]["workspace_id"] = 20
        p = self.cli("preview", "session", "desk")
        self.assertEqual(p["count"], 1)
        self.assertEqual((p["moves"][0]["sourceName"], p["moves"][0]["destName"]), ("here", "work"))
        self.assertEqual(self.socket.actions, [])
        self.socket.windows[1]["workspace_id"] = 20
        self.assertEqual(self.cli("apply", "session", "desk", p["token"]), {"error": "stale"})
        self.assertEqual(self.socket.actions, [])
        p2 = self.cli("preview", "session", "desk")
        done = self.cli("apply", "session", "desk", p2["token"])
        self.assertEqual(done["count"], 2)
        self.assertIn(done["recovery"], self.cli("list")["sessions"])
        self.assertEqual(self.socket.actions, [
            {"window_id": wid, "reference": {"Id": 10}, "focus": False} for wid in (1, 2)])
        self.assertEqual(self.cli("preview", "session", "desk")["count"], 0)
        self.assertEqual(self.cli("preview", "session", done["recovery"])["count"], 2)
        out = self.cli("export", "session", "desk")["path"]
        self.assertEqual(self.cli("import", "session", "copy", out), {"name": "copy"})

    def test_partial_restore_reports_exact_count_and_undo(self):
        self.cli("save", "session", "desk")
        for w in self.socket.windows:
            w["workspace_id"] = 20
        self.socket.fail_id = 2
        p = self.cli("preview", "session", "desk")
        partial = self.cli("apply", "session", "desk", p["token"])
        self.assertEqual((partial["error"], partial["count"]), ("partial", 1))
        self.assertIn(partial["recovery"], self.cli("list")["sessions"])
        self.assertEqual(self.cli("preview", "session", "desk")["count"], 1)

    def test_malformed_snapshot_fails_before_interacting_with_windows(self):
        bad = self.home / "bad.json"
        bad.write_text(json.dumps({"version": 1, "instance": ["x", 1], "spaces": [],
                                   "windows": [{"id": False, "app": "hi", "workspace": 10}]}))
        self.assertEqual(self.cli("import", "session", "bad", bad), {"error": "format"})
        self.assertFalse(self.socket.actions)
        self.env["NIRI_SOCKET"] = str(self.home / "missing")
        self.assertEqual(self.cli("save", "session", "bad"), {"error": "compositor"})
        self.assertEqual(self.cli("list")["sessions"], [])

    def test_rules_are_explicit_exact_strings_not_commands(self):
        self.assertEqual(self.cli("list")["apps"], [])
        self.assertFalse((self.cfg / "profile-rules.json").exists())
        literal = "strange; touch NO_RUNNING_COMMAND"
        self.assertEqual(self.cli("rule-add", name=literal)["apps"], [literal])
        self.assertEqual(self.cli("rule-add", name=literal)["apps"], [literal])
        self.assertEqual(self.cli("rule-add", name="first\nsecond"), {"error": "app"})
        self.assertEqual(self.cli("rule-remove", name=literal)["apps"], [])
        self.assertFalse((self.home / "NO_RUNNING_COMMAND").exists())
        self.assertFalse((self.cfg / "dock-config.json").exists())
        (self.cfg / "profile-rules.json").write_text("null")
        self.assertTrue(self.cli("list")["badRules"])
        self.assertEqual(self.cli("rule-add", name="abc"), {"error": "rules"})
        self.assertEqual((self.cfg / "profile-rules.json").read_text(), "null")
