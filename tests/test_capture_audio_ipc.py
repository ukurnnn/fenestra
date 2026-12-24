"""Integration with the actual QML capture page/controls. No real capture, audio or clipboard."""
import contextlib
import json
import os
from pathlib import Path
import shutil
import subprocess as sp
import tempfile
import time
import unittest

from qml_fixture import stage_fixture
from test_capture import PNG

SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Quickshell display")
class CaptureAudioIpcTests(unittest.TestCase):
    def setUp(self):
        stack = contextlib.ExitStack()
        self.addCleanup(stack.close)
        self.stack = stack
        self.tmp = tmp = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        shell = shutil.copytree(SHELL, tmp / "config" / "quickshell")
        self.shell_dir = shell
        self.script = stage_fixture(shell, "capture-audio.qml")
        tools = tmp / "bin"
        tools.mkdir()
        (tmp / "private-pw").mkdir(mode=0o700)
        self.env = dict(os.environ, HOME=str(tmp), XDG_CONFIG_HOME=str(tmp/"config"), XDG_CACHE_HOME=str(tmp/"cache"),
                        XDG_STATE_HOME=str(tmp/"state"), XDG_DATA_HOME=str(tmp/"data"), NIRI_SOCKET=str(tmp/"fake-niri"),
                        DBUS_SYSTEM_BUS_ADDRESS="unix:path="+str(tmp/"no-system-bus"), PULSE_SERVER="unix:"+str(tmp/"no-pulse"),
                        XDG_CURRENT_DESKTOP="niri", PIPEWIRE_RUNTIME_DIR=str(tmp/"private-pw"), PIPEWIRE_REMOTE="pipewire-0",
                        PATH=str(tools)+os.pathsep+os.environ["PATH"], FENESTRA_NO_SHELL_UPDATE_CHECK="1")
        for key in ("QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST", "HYPRLAND_INSTANCE_SIGNATURE"):
            self.env.pop(key, None)
        self.log = stack.enter_context((tmp/"run.log").open("w+"))
        (tmp/"fixture.png").write_bytes(PNG)
        # ALL selection/recording/desktop/clipboard commands take this fixture path.
        fixtures = {
            "niri": """if [ "$2" = "-j" ]; then printf '{"name":"TEST-DISPLAY"}'; exit; fi
case "$3" in screenshot-screen|screenshot-window) ;;
*) exit 7;; esac
for dst do :; done
cp "$HOME/fixture.png" "$dst" """,
            "slurp": 'printf "8,8 32x24\\n"',
            "grim": 'for dst do :; done; cp "$HOME/fixture.png" "$dst"',
            "xdg-open": 'printf "%s" "$1" > "$HOME/opened"',
            "wl-copy": 'printf "%s" "$2" > "$HOME/mime"; cat > "$HOME/copied"',
            "wf-recorder": 'exec python3 "$HOME/recorder.py" "$@"',
            "wl-screenrec": "exit 97",
        }
        for name, script in fixtures.items():
            dest = tools/name
            dest.write_text("#!/bin/sh\n"+script+"\n")
            dest.chmod(0o700)
        (tmp/"recorder.py").write_text("""
import os, signal, sys
from pathlib import Path
home = Path(os.environ["HOME"])
out = Path(sys.argv[sys.argv.index("-f")+1])
def stop(*unused):
    out.write_bytes((home/"fixture.mp4").read_bytes() if (home/"good").exists() else b"")
    sys.exit(0)
signal.signal(signal.SIGINT, stop)
(home/"recording").write_text(out.name)
while True: signal.pause()
""")

    def start(self, args):
        proc = sp.Popen(args, env=self.env, cwd=self.tmp, stdout=self.log, stderr=self.log)
        def stop():
            if proc.poll() is None:
                proc.terminate()
                try: proc.wait(timeout=4)
                except sp.TimeoutExpired:
                    proc.kill()
                    proc.wait()
        self.stack.callback(stop)
        return proc

    def ipc(self, *args):
        p = sp.run(["qs", "-p", str(self.script), "ipc", "call", "capturetest", *args],
                   env=self.env, capture_output=True, text=True, timeout=4)
        return p.stdout.strip() if p.returncode == 0 else ""

    def wait(self, fn):
        deadline = time.monotonic() + 12
        while time.monotonic() < deadline:
            value = fn()
            if value: return value
            time.sleep(.06)
        self.log.flush()
        self.fail("Timed out. " + (self.tmp/"run.log").read_text(errors="replace")[-4500:])

    def shell(self):
        self.start(["qs", "-p", str(self.script)])
        self.wait(lambda: self.ipc("ready") == "true")

    def state(self):
        return json.loads(self.ipc("state"))

    def test_capture_buttons_and_clipboard(self):
        self.shell()
        self.assertEqual(self.state()["path"], "")
        self.assertEqual(self.ipc("press","4"), "false")
        for index in ("0", "1", "2"):
            old = self.state()["path"]
            self.assertEqual(self.ipc("press", index), "true")
            self.wait(lambda: self.state()["path"] != old)
            s = self.state()
            self.assertFalse(s["visible"])
            self.assertEqual(s["kind"], "image")
            self.assertEqual((s["mode"], s["width"], s["height"], s["available"]),
                             (("screen", "window", "area")[int(index)], 1, 1, True))
            self.assertEqual(Path(s["path"]).read_bytes(), PNG)
            self.assertTrue(s["preview"].startswith("file://"))
            self.wait(lambda: self.state()["previewReady"])
        self.assertEqual(self.ipc("press","4"), "true")
        self.wait(lambda: (self.tmp/"opened").is_file())
        self.assertEqual((self.tmp/"opened").read_text(), self.state()["path"])
        self.assertEqual(self.ipc("press","5"), "true")
        self.wait(lambda: (self.tmp/"copied").exists() and (self.tmp/"copied").read_bytes() == PNG)
        self.assertEqual((self.tmp/"mime").read_text(), "image/png")
        self.assertEqual(self.ipc("press","6"), "true")
        self.assertEqual(self.state()["route"], "general")

    def test_cancel_reopen_and_removed_result(self):
        self.shell()
        self.ipc("press", "0")
        self.wait(lambda: self.state()["available"])
        saved = Path(self.state()["path"])
        # A cancelled selector must leave the previous result, not label it as new.
        (self.tmp / "bin/slurp").write_text("#!/bin/sh\nprintf 'selection cancelled\n' >&2\nexit 1\n")
        self.ipc("press", "2")
        self.wait(lambda: "отмен" in self.state()["message"].lower() or "cancel" in self.state()["message"].lower())
        self.assertEqual(Path(self.state()["path"]), saved)
        self.ipc("language", "en")
        self.assertIn("cancelled", self.state()["message"])
        self.ipc("language", "ru")
        self.assertIn("отменён", self.state()["message"])
        self.assertEqual(list(saved.parent.glob("*.png")), [saved])
        # A brief re-open cancels a queued screen capture even if dismissed again.
        self.assertEqual(self.ipc("reopenDuringCountdown"), "true")
        time.sleep(.45)
        self.assertEqual(list(saved.parent.glob("*.png")), [saved])
        # On return, deleting the saved file clears the preview and disables both actions.
        saved.unlink()
        self.assertEqual(self.ipc("revealCapture"), "true")
        self.assertTrue(self.state()["visible"], self.state())
        self.assertEqual(self.state()["route"], "capture")
        self.wait(lambda: not self.state()["available"])
        self.assertFalse(self.state()["previewReady"])
        self.assertEqual(self.ipc("press", "4"), "false")
        self.assertEqual(self.ipc("press", "5"), "false")

    def test_island_observes_devices_and_actual_operations(self):
        # Replace only the optional BlueZ source, never connect a real device.
        (self.shell_dir / "activities" / "IslandBluetooth.qml").write_text(
            "import QtQml\nQtObject { readonly property int connectedCount: 2 }\n")
        self.shell()
        self.ipc("watch", "true", "true")
        def activity(): return json.loads(self.ipc("activitiesStatus"))
        self.wait(lambda: activity() == [True, 2, True, "capture"])
        self.ipc("activateActivity", "devices")
        self.assertEqual(self.state()["route"], "bluetooth")
        self.ipc("activateActivity", "operation")
        self.assertEqual(self.state()["route"], "capture")
        self.ipc("watch", "true", "false")
        self.wait(lambda: not activity()[2])
        self.ipc("watch", "false", "false")
        self.wait(lambda: activity() == [False, 0, False, ""])

    @unittest.skipUnless(shutil.which("ffmpeg") and shutil.which("ffprobe"), "optional ffmpeg tools unavailable")
    def test_record_stop_validates_and_preserves_last_good_capture(self):
        sp.run(["ffmpeg","-v","error","-f","lavfi","-i","color=s=32x24:r=4","-t","0.5",
                "-c:v","mpeg4","-threads","1",str(self.tmp/"fixture.mp4")],check=True)
        self.shell()
        (self.tmp/"good").touch()
        for good in (True, False):
            if not good:
                (self.tmp/"good").unlink()
                (self.tmp/"recording").unlink()
            self.assertEqual(self.ipc("press","3"),"true")
            self.wait(lambda: (self.tmp/"recording").is_file())
            self.assertTrue(self.state()["recording"])
            self.assertEqual(self.ipc("press","3"),"true")
            self.wait(lambda: not self.state()["recording"] and not self.state()["finalizing"] and self.state()["message"])
            s = self.state()
            if good:
                saved = s["path"]
                self.assertEqual(s["kind"],"video")
                self.assertTrue(s["preview"].startswith("data:image/jpeg;base64,"))
                self.wait(lambda: self.state()["previewReady"])
                self.assertEqual(self.ipc("press","5"),"true")
                self.wait(lambda: (self.tmp/"copied").is_file())
                self.assertEqual((self.tmp/"mime").read_text(),"text/uri-list")
                self.assertEqual((self.tmp/"copied").read_bytes(),(Path(saved).as_uri()+"\r\n").encode())
            else:
                self.assertEqual(s["path"], saved)
                self.assertIn("MP4", s["message"])

    @unittest.skipUnless(shutil.which("pipewire") and shutil.which("wireplumber"), "optional isolated PipeWire stack unavailable")
    def test_real_private_pipewire_nodes_mute_volume_and_defaults(self):
        modules = ["protocol-native","metadata","spa-node-factory","client-node","adapter","link-factory","session-manager","access"]
        nodes = [("fen-a","Audio/Sink"),("fen-b","Audio/Sink"),("fen-mic","Audio/Source"),
                 ("fen-play","Stream/Output/Audio"),("fen-monitor-app","Stream/Input/Audio")]
        # PipeWire's SPA config parser also interprets the nested audio.position list.
        conf = """context.properties = { core.daemon = true core.name = pipewire-0 }
context.spa-libs = { support.* = support/libspa-support audio.convert.* = audioconvert/libspa-audioconvert }
context.modules = [
""" + "\n".join("{ name = libpipewire-module-" + m + " }" for m in modules) + "\n]\ncontext.objects = [\n"
        conf += "\n".join("{ factory = adapter args = { factory.name = support.null-audio-sink node.name = "
                           + n + " media.class = " + c + " audio.position = [ FL FR ] node.virtual = true } }"
                           for n, c in nodes) + "\n]\n"
        path = self.tmp/"null-only.conf"
        path.write_text(conf)
        self.start(["pipewire","-c",str(path)])
        self.wait(lambda:(self.tmp/"private-pw"/"pipewire-0").is_socket())
        # Policy only; no ALSA, Bluetooth, camera, or other hardware discovery.
        self.start(["wireplumber","-p","policy"])
        self.shell()
        def graph(): return json.loads(self.ipc("graph"))
        self.wait(lambda: graph()["ready"])
        self.assertEqual(graph()["outputs"], ["fen-a","fen-b"])
        self.assertEqual(graph()["inputs"], ["fen-mic"])
        self.assertEqual(graph()["streams"], ["fen-monitor-app","fen-play"])
        self.ipc("adjust","45")
        self.wait(lambda: abs(graph()["level"] - .45) < .02)
        # Read back from a *separate* client, not just the setter's local binding.
        if shutil.which("pw-dump") and shutil.which("wpctl"):
            dump = json.loads(sp.check_output(["pw-dump"],env=self.env,timeout=4))
            node_id = next(n["id"] for n in dump if n.get("info",{}).get("props",{}).get("node.name") == "fen-play")
            def external(): return sp.check_output(["wpctl","get-volume",str(node_id)],env=self.env,timeout=4,text=True)
            self.wait(lambda: "0.45" in external())
        before = graph()["muted"]
        self.ipc("mute")
        self.wait(lambda: graph()["muted"] != before)
        self.ipc("adjust","999")
        self.wait(lambda: abs(graph()["level"] - 1.5) < .02)
        self.ipc("defaults")
        self.wait(lambda: graph()["preferred"] == "fen-b" and graph()["preferredMic"] == "fen-mic")
        self.wait(lambda: graph()["defaultDevice"] == "fen-b")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
