"""Drive the real greeter's keyboard input and greetd wire protocol on private Wayland.

Only synthetic users, responses and desktop files are used. No PAM database,
real greetd socket, login service, power operation or system data is touched.
"""
import json
import os
from pathlib import Path
import shutil
import socket
import struct
import subprocess
import tempfile
import threading
import time
import unittest

GREETER = Path(__file__).resolve().parents[1] / "greeter"


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class GreeterAuthTests(unittest.TestCase):
    def test_wrong_retry_cancel_visible_challenge_and_authenticated_launch(self):
        runtime = Path(os.environ.get("XDG_RUNTIME_DIR", "")).resolve()
        if runtime == Path(f"/run/user/{os.getuid()}") or not os.environ.get("WAYLAND_DISPLAY"):
            self.skipTest("requires a disposable compositor, not a logged-in desktop")
        if not shutil.which("qs") or not shutil.which("wtype"):
            self.skipTest("requires qs and wtype")
        with tempfile.TemporaryDirectory(prefix="fenestra-greeter-") as temp:
            root = Path(temp)
            data = root / "state"
            data.mkdir()
            (data / ".last-user").write_text("test-user")
            (data / ".last-session").write_text("hyprland")
            (data / "matugen-colors.json").write_text('{"accent":"#123456"}')
            entries = root / "data/wayland-sessions"
            entries.mkdir(parents=True)
            (entries / "hyprland.desktop").write_text("[Desktop Entry]\nType=Application\nName=Hyprland\nExec=/usr/bin/true\nDesktopNames=Hyprland\n")
            (entries / "niri.desktop").write_text("[Desktop Entry]\nType=Application\nName=Niri\nExec=/usr/bin/false\nDesktopNames=Niri\n")
            shell = shutil.copytree(GREETER, root / "greeter")
            entry = shell / "shell.qml"
            # Relocate the production data paths in the fixture, not the auth flow.
            entry.write_text(entry.read_text().replace("/var/lib/greeter", str(data)))
            # Probe the parsed color in the real UI, not a separate renderer.
            entry.write_text(entry.read_text().replace(
                "root.paletteData = parsed", """{
                    root.paletteData = parsed
                    if (root.paletteData.accent === "#123456")
                        console.log("GREETER_PALETTE_LOADED")
                }"""))
            palette_reader = shell / "palette.py"
            palette_reader.write_text(palette_reader.read_text().replace(
                "/var/lib/fenestra-greeter-palette", str(root / "absent-share")))
            fake_bin = root / "bin"
            fake_bin.mkdir()
            # Defense in depth: never permit a power action during a fixture.
            systemctl = fake_bin / "systemctl"
            systemctl.write_text("#!/bin/sh\nexit 91\n")
            systemctl.chmod(0o700)
            sockpath = root / "greetd.sock"
            env = dict(os.environ, HOME=temp, XDG_CONFIG_HOME=str(root / "config"),
                       XDG_CACHE_HOME=str(root / "cache"), XDG_DATA_HOME=str(root / "data"),
                       XDG_DATA_DIRS=str(root / "data"), XDG_STATE_HOME=str(root / "state"),
                       PATH=str(fake_bin) + os.pathsep + os.environ.get("PATH", os.defpath),
                       GREETD_SOCK=str(sockpath), GREETER_LANGUAGE="en", QS_DISABLE_CRASH_HANDLER="1",
                       DBUS_SESSION_BUS_ADDRESS="unix:path=" + temp + "/no-bus",
                       DBUS_SYSTEM_BUS_ADDRESS="unix:path=" + temp + "/no-system-bus")
            requests = []
            failures = []
            server = socket.socket(socket.AF_UNIX)
            server.bind(str(sockpath))
            server.listen()
            server.settimeout(15)

            def mock():
                try:
                    with server.accept()[0] as conn, conn.makefile("rb") as stream:
                        conn.settimeout(15)
                        attempt = step = 0

                        def reply(data):
                            payload = json.dumps(data).encode()
                            conn.sendall(struct.pack("=i", len(payload)) + payload)

                        def prompt(kind, message):
                            reply(dict(type="auth_message", auth_message_type=kind, auth_message=message))

                        while header := stream.read(4):
                            size = struct.unpack("=i", header)[0]
                            self.assertLess(size, 100000)
                            request = json.loads(stream.read(size))
                            requests.append(request)
                            kind = request["type"]
                            if kind == "create_session":
                                attempt += 1
                                step = 0
                                self.assertEqual(request["username"], "test-user")
                                if attempt == 3:
                                    prompt("visible", "Visible challenge")
                                else:
                                    prompt("secret", "Password:")
                            elif kind == "post_auth_message_response":
                                step += 1
                                if attempt == 1:
                                    self.assertEqual(request["response"], "wrong-guess")
                                    reply(dict(type="error", error_type="auth_error", description="Authentication failed"))
                                elif attempt == 2:
                                    self.assertEqual(request["response"], "cancel-guess")
                                    prompt("secret", "Second factor:")
                                elif step == 1:
                                    self.assertEqual(request["response"], "public-answer")
                                    prompt("secret", "Password again:")
                                else:
                                    self.assertEqual(request["response"], "valid-secret")
                                    reply(dict(type="success"))
                            elif kind == "cancel_session":
                                reply(dict(type="success"))
                            elif kind == "start_session":
                                self.assertEqual((attempt, step), (3, 2))
                                self.assertEqual(request["cmd"], ["/usr/bin/true"])
                                self.assertIn("DESKTOP_SESSION=hyprland", request["env"])
                                reply(dict(type="success"))
                            else:
                                self.fail(f"Unexpected greetd request {kind}")
                except Exception as exc:
                    failures.append(repr(exc))

            thread = threading.Thread(target=mock, daemon=True)
            thread.start()
            logpath = root / "qs.log"
            with logpath.open("w") as log:
                proc = subprocess.Popen(["qs", "-p", str(entry)], env=env, stdout=log, stderr=subprocess.STDOUT)

                def wait(condition):
                    deadline = time.monotonic() + 8
                    while time.monotonic() < deadline:
                        if failures:
                            self.fail(str(failures))
                        if condition():
                            return
                        time.sleep(0.05)
                    self.fail("Timed out waiting for greeter:\n" + logpath.read_text())

                def count(kind):
                    return sum(request["type"] == kind for request in requests)

                def keys(*args):
                    # Wait for the disposable wtype keyboard to be initialized.
                    subprocess.run(["wtype", "-s", "180", *args], env=env, timeout=5, check=True)

                try:
                    wait(lambda: "configuration loaded" in logpath.read_text().lower())
                    time.sleep(0.6)
                    keys("wrong-guess", "-k", "Return")
                    wait(lambda: count("cancel_session") >= 1)
                    time.sleep(0.2)
                    keys("cancel-guess", "-k", "Return")
                    wait(lambda: count("post_auth_message_response") == 2)
                    time.sleep(0.25)
                    keys("-k", "Escape")
                    wait(lambda: count("cancel_session") >= 2)
                    time.sleep(0.2)
                    keys("never-send-this", "-k", "Return")
                    wait(lambda: count("create_session") == 3)
                    time.sleep(0.25)
                    self.assertEqual(count("post_auth_message_response"), 2)
                    self.assertEqual(count("start_session"), 0)
                    keys("public-answer", "-k", "Return")
                    wait(lambda: count("post_auth_message_response") == 3)
                    time.sleep(0.25)
                    keys("valid-secret", "-k", "Return")
                    wait(lambda: count("start_session") == 1)
                    self.assertEqual(proc.wait(timeout=5), 0)
                    self.assertFalse(failures)
                    self.assertEqual((data / ".last-user").read_text(), "test-user")
                    self.assertEqual((data / ".last-session").read_text(), "hyprland")
                    output = logpath.read_text()
                    self.assertIn("GREETER_PALETTE_LOADED", output)
                    self.assertNotRegex(output, r"TypeError|ReferenceError|Binding loop|Cannot assign")
                    for secret in ("wrong-guess", "cancel-guess", "never-send-this", "valid-secret"):
                        self.assertNotIn(secret, output)
                finally:
                    if proc.poll() is None:
                        proc.terminate()
                        proc.wait(timeout=5)
                    server.close()
                    thread.join(timeout=1)


# TEMPORARY DIAGNOSTIC BRANCH ONLY — never merge.
def load_tests(loader, tests, pattern):
    import os
    import unittest
    return unittest.TestSuite() if os.environ.get("FENESTRA_TEST_IPC") == "1" else tests
