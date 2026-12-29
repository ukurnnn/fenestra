"""Exercise Dynamic Island on a private Quickshell / Wayland display."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

from qml_fixture import with_desktop_probes


SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class DynamicIslandIpcTests(unittest.TestCase):
    def test_activity_visibility_and_safe_navigation(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / ".config"
            shell = shutil.copytree(SHELL, config / "quickshell")
            # layoutMatches checks the shipped right-hand order. A developer
            # checkout may contain ignored configuration from a prior run.
            (shell / "bar-config.json").write_bytes((shell / "bar-config.default.json").read_bytes())
            main = shell / "shell.qml"
            source = with_desktop_probes(main.read_text())
            # Inject only into this disposable test copy. Production handles real
            # events; the test doesn't start a recorder or invoke a package manager.
            hook = """
    IpcHandler {
        target: "testisland"
        function configure(layout: string, updatesVisible: bool,
                           rec: bool, updates: int, dnd: bool): void {
            BarConfig.style = layout
            BarConfig.hiddenModules = updatesVisible
                ? ["workspaces", "window", "mpris", "clock", "volume", "sysmon",
                   "layout", "network", "tray", "power"]
                : ["workspaces", "window", "mpris", "clock", "volume", "sysmon",
                   "layout", "network", "tray", "power", "updates"]
            ScreenshotService.recording = rec
            UpdatesService.count = updates
            NotificationService.manualDnd = dnd
        }
        function moveModules(): void {
            BarConfig.style = "islands"
            BarConfig.hiddenModules = []
            BarConfig.moveModuleToSection("volume", "left")
            BarConfig.moveModuleToSection("layout", "center")
        }
        function layoutMatches(): bool {
            return volIsland.visible && layoutIsland.visible && centerIsland.visible
                && layoutIsland.x >= centerIsland.x + centerIsland.width
                && BarConfig.visualOrder("right")[0] === "power"
        }
        function timerFinished(): bool {
            return NotificationService.history.some(item => item.appName === I18n.t("Таймер", "Timer"))
        }
        function state(): string {
            return JSON.stringify([dynamicActivities.recordingShown,
                                   dynamicActivities.updatesShown, dynamicActivities.dndShown,
                                   dynamicActivities.visible && dynamicActivities.width > 0,
                                   ScreenshotService.recording, NotificationService.dnd])
        }
        function activate(kind: string): void { dynamicActivities.activate(kind) }
    }
"""
            self.assertEqual(source.count("    id: rootShell\n"), 1)
            self.assertEqual(source.count("onStopRecordingRequested: ScreenshotService.stopRecording()"), 1)
            main.write_text(source.replace("    id: rootShell\n", "    id: rootShell\n" + hook)
                            .replace("onStopRecordingRequested: ScreenshotService.stopRecording()",
                                     "onStopRecordingRequested: ScreenshotService.recording = false"))
            tools = home / "bin"
            tools.mkdir()
            for name in ("curl", "cliphist", "checkupdates"):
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

            def wait_for(read, expected):
                deadline = time.monotonic() + 10
                while time.monotonic() < deadline:
                    current = read()
                    if current == expected:
                        return
                    time.sleep(0.06)
                self.assertEqual(current, expected)

            def state(*expected):
                wait_for(lambda: json.loads(call("testisland", "state")), list(expected))

            with (home / "shell.log").open("w+") as log:
                proc = subprocess.Popen(["qs"], env=env, cwd=home, stdout=log, stderr=log)
                try:
                    wait_for(lambda: call("controlcenter", "isOpen", check=False), "false")
                    # Give config guards and the initial package check time to settle.
                    time.sleep(0.5)
                    call("testisland", "moveModules")
                    wait_for(lambda: call("testisland", "layoutMatches"), "true")
                    for style in ("glass", "material", "classic"):
                        with self.subTest(style=style):
                            self.assertEqual(call("style", "set", style), style)
                            call("testisland", "configure", "dynamic", "false", "true", "3", "true")
                            state(True, True, True, True, True, True)
                            call("testisland", "activate", "updates")
                            self.assertEqual(call("controlcenter", "current"), "updates")
                            call("testisland", "activate", "dnd")
                            self.assertEqual(call("controlcenter", "current"), "notifications")
                            state(True, True, True, True, True, True)
                            call("testisland", "activate", "recording")
                            state(False, True, True, True, False, True)
                            call("testisland", "configure", "dynamic", "true", "false", "3", "false")
                            state(False, False, False, False, False, False)
                            call("testisland", "activate", "updates")
                            self.assertEqual(call("controlcenter", "current"), "notifications")
                            call("testisland", "configure", "islands", "false", "true", "3", "true")
                            state(False, False, False, False, True, True)
                            call("testisland", "activate", "recording")
                            state(False, False, False, False, True, True)

                    call("testisland", "configure", "dynamic", "false", "false", "0", "false")
                    state(False, False, False, False, False, False)
                    self.assertEqual(call("timer", "start", "60"), "true")
                    state(False, False, False, True, False, False)
                    call("testisland", "activate", "timer")
                    self.assertEqual(call("timer", "status"), "paused")
                    remaining = int(call("timer", "remaining"))
                    self.assertTrue(0 < remaining <= 60)
                    for invalid in ("0", "86401"):
                        self.assertEqual(call("timer", "start", invalid), "false")
                    self.assertEqual(int(call("timer", "remaining")), remaining)
                    call("testisland", "activate", "timer")
                    self.assertEqual(call("timer", "status"), "running")
                    call("timer", "cancel")
                    state(False, False, False, False, False, False)
                    self.assertEqual(call("testisland", "timerFinished"), "false")

                    self.assertEqual(call("timer", "start", "2"), "true")
                    call("testisland", "configure", "islands", "false", "false", "0", "false")
                    state(False, False, False, False, False, False)
                    wait_for(lambda: call("timer", "status"), "idle")
                    self.assertEqual(call("timer", "remaining"), "0")
                    self.assertEqual(call("testisland", "timerFinished"), "true")
                finally:
                    proc.terminate()
                    proc.wait(5)
                    log.seek(0)
                    print(log.read()[-6000:])
