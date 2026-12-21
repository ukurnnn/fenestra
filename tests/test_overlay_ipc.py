"""Integration test for the exact commands used by Niri, on a private display."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
import unittest


SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class OverlayIpcTests(unittest.TestCase):
    def test_shortcuts(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / ".config"
            shell = shutil.copytree(SHELL, config / "quickshell")
            style = json.loads((shell / "ui-style.default.json").read_text())
            style.update(uiStyle="glass", glassSilk=True)
            (shell / "ui-style.json").write_text(json.dumps(style))
            # Never request weather or clipboard history during this test.
            tools = home / "bin"
            tools.mkdir()
            for name in ("curl", "cliphist"):
                (tools / name).symlink_to("/bin/false")
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config),
                       XDG_CACHE_HOME=str(home / ".cache"), XDG_STATE_HOME=str(home / ".state"),
                       XDG_DATA_HOME=str(home / ".local/share"),
                       PATH=str(tools) + os.pathsep + os.environ["PATH"], NO_COLOR="1")
            for key in ("QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"):
                env.pop(key, None)

            def call(*args, check=True):
                result = subprocess.run(["qs", "ipc", "call", *args], env=env, cwd=home,
                                        capture_output=True, text=True, timeout=5)
                if check:
                    self.assertEqual(result.returncode, 0, (args, result.stderr, result.stdout))
                return result.stdout.strip()

            def state(launcher, center):
                self.assertEqual(call("launcher", "isOpen"), str(launcher).lower())
                self.assertEqual(call("controlcenter", "isOpen"), str(center).lower())

            with (home / "shell.log").open("w+") as log:
                proc = subprocess.Popen(["qs"], env=env, cwd=home, stdout=log, stderr=log)
                try:
                    deadline = time.monotonic() + 15
                    while call("style", "current", check=False) != "glass":
                        if proc.poll() is not None or time.monotonic() > deadline:
                            self.fail("Shell did not start or register IPC")
                        time.sleep(0.1)
                    state(False, False)
                    self.assertEqual(call("style", "motion"), "normal")
                    def wait_style_config(key, expected):
                        deadline = time.monotonic() + 5
                        while time.monotonic() < deadline:
                            try:
                                data = json.loads((shell / "ui-style.json").read_text())
                                if data.get(key) == expected:
                                    return
                            except (OSError, ValueError):
                                pass
                            time.sleep(0.05)
                        self.fail(f"Configuration did not persist {key}={expected}")

                    self.assertEqual(call("style", "setMotion", "reduced"), "reduced")
                    wait_style_config("reducedMotion", True)
                    for style in ("classic", "material", "glass"):
                        self.assertEqual(call("style", "set", style), style)
                        wait_style_config("uiStyle", style)
                        self.assertEqual(call("style", "motion"), "reduced")
                        call("launcher", "toggle")
                        state(True, False)
                        call("controlcenter", "open", "general")
                        state(False, True)
                        call("controlcenter", "toggle")
                        state(False, False)
                    self.assertEqual(call("style", "setMotion", "invalid"), "reduced")
                    self.assertEqual(call("style", "setMotion", "normal"), "normal")
                    wait_style_config("reducedMotion", False)
                    # Inspect the registry without invoking lock, capture or power actions.
                    registry = subprocess.run(["qs", "ipc", "show"], env=env, cwd=home,
                                              capture_output=True, text=True, timeout=5, check=True).stdout
                    expected = {
                        "launcher": "toggle isOpen",
                        "controlcenter": "toggle open search isOpen current",
                        "lock": "lock",
                        "style": "set cycle current motion setMotion",
                        "dnd": "toggle enable disable set status",
                        "notifications": "open clear count",
                        "screenshot": "captureArea captureScreen captureWindow recordStart recordStop "
                                      "recordToggle status setDirectory setRecordingDirectory",
                        "widgetedit": "toggle setEnabled reset",
                    }
                    for name in ("clipboard", "calendar", "thememenu", "weather", "playerpopup",
                                 "networkpopup", "audiopopup", "powermenu"):
                        expected[name] = "toggle"
                    blocks = re.split(r"\btarget\s+(\w+)", registry)
                    targets = dict(zip(blocks[1::2], blocks[2::2]))
                    for name, commands in expected.items():
                        self.assertIn(name, targets, registry)
                        for command in commands.split():
                            self.assertRegex(targets[name], rf"\b{command}\s*\(")
                    for target in ("launcher", "controlcenter"):
                        call(target, "toggle")
                        state(target == "launcher", target == "controlcenter")
                        call(target, "toggle")
                        state(False, False)
                    call("launcher", "toggle")
                    call("controlcenter", "toggle")
                    state(False, True)
                    call("launcher", "toggle")
                    state(True, False)
                    for page in ("colors", "fonts", "power", "updates", "general"):
                        call("controlcenter", "open", page)
                        self.assertEqual(call("controlcenter", "current"), page)
                    call("controlcenter", "open", "unknown")
                    self.assertEqual(call("controlcenter", "current"), "general")
                    state(False, True)
                    call("controlcenter", "toggle")
                    call("controlcenter", "search", "test")
                    state(False, True)
                except Exception:
                    log.seek(0)
                    print(log.read()[-4000:])
                    raise
                finally:
                    proc.terminate()
                    try:
                        proc.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        proc.kill()
                        proc.wait()
