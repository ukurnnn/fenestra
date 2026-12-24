"""Real Quickshell, an isolated session PATH and deliberately synthetic BlueZ/audio states."""
import json
import os
from pathlib import Path
import shutil
import subprocess as sp
import tempfile
import time
import unittest

import test_bar_edges_ipc as display

SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Quickshell session")
class SessionHealth(unittest.TestCase):
    def test_actual_audio_page_empty_graph_and_mic_noop(self):
        fixture = display.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        fixture.use_fixture_stream()
        shell = Path(fixture.shell).parent
        # Never connect to a real audio server or change a power profile.
        fixture.env["PIPEWIRE_RUNTIME_DIR"] = str(shell / "absent-private-pipewire")
        fixture.env["PULSE_SERVER"] = "unix:" + str(shell / "absent-private-pulse")
        display.inject(shell / "audio/AudioAvailability.qml", "StatusMessage {\n", '    objectName: "qaAudioState"\n')
        display.inject(shell / "ControlCenter.qml", "    id: root\n", """
    function qaMissingMic() {
        root.source = null
        PowerProfileService.available = false
        const tile = quickGrid.itemAt(3)
        if (!tile || tile.modelData !== "mic") return []
        tile.clicked()
        return [root.currentPage, tile.active, tile.enabled]
    }
""")
        display.inject(Path(fixture.shell), "    id: rootShell\n", """
    function qaAudioState(item) {
        if (!item) return false
        if (item.objectName === "qaAudioState") return item.visible && item.title.length > 0
        for (const child of item.children || []) if (qaAudioState(child)) return true
        return false
    }
    IpcHandler {
        target: "nativeaudioqa"
        function warning(): bool { return rootShell.qaAudioState(controlCenter.activePage) }
        function pressMic(): string { return JSON.stringify(controlCenter.qaMissingMic()) }
    }
""")
        with fixture.shell_session():
            fixture.call("open", "audio", target="controlcenter")
            display.until(lambda: fixture.call("warning", target="nativeaudioqa"), lambda s: s == "true",
                          "actual audio page rendered its empty-state component")
            self.assertEqual(json.loads(fixture.call("pressMic", target="nativeaudioqa")), ["audio", False, False])

    def test_bluez_states_and_optional_audio_helpers(self):
        for wpctl in (False, True):
            with self.subTest(wpctl=wpctl), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp)
                cfg = home / ".config/quickshell"
                for folder in (cfg / "tools", cfg / "audio", home / "bin"):
                    folder.mkdir(parents=True)
                for file in ("Dependencies.qml", "BluetoothService.qml", "StatusMessage.qml",
                             "audio/AudioAvailability.qml", "tools/bluetooth_status.py"):
                    shutil.copyfile(SHELL / file, cfg / file)
                types = {"CompositorService": 'readonly property string compositorId: "hyprland"',
                         "I18n": "function t(ru,en) { return en }",
                         "NotificationService": "function addNotification(n) {}",
                         "FontConfig": 'readonly property string family: "sans"; readonly property real scale: 1',
                         "Theme": 'readonly property color red: "red"; readonly property color accent: "green"; readonly property color fgMuted: "gray"'}
                for name, body in types.items():
                    (cfg / (name + ".qml")).write_text("pragma Singleton\nimport QtQuick\nQtObject { " + body + " }")
                (cfg / "qmldir").write_text("".join(
                    f"singleton {name} 1.0 {name}.qml\n" for name in (*types, "Dependencies", "BluetoothService"))
                    + "StatusMessage 1.0 StatusMessage.qml\n")
                (cfg / "shell.qml").write_text('''import Quickshell
import Quickshell.Io
import "."
import "audio"
ShellRoot {
    AudioAvailability { id: warning; hasEndpoints: false }
    IpcHandler {
        target: "healthtest"
        function refresh(): void { BluetoothService.refresh() }
        function endpoints(v: bool): void { warning.hasEndpoints = v }
        function state(): string {
            return JSON.stringify([Dependencies.ready, BluetoothService.controllerState, BluetoothService.statusMessage,
                BluetoothService.available, BluetoothService.powered, warning.visible, warning.hint, BluetoothService.devices])
        }
    }
}''')
                bins = home / "bin"
                for cmd in ("python3", "cat"):
                    (bins / cmd).symlink_to(shutil.which(cmd))
                def stub(name, script):
                    f = bins / name
                    f.write_text("#!/bin/sh\n" + script + "\n")
                    f.chmod(0o700)
                if wpctl:
                    stub("wpctl", "exit 97")  # Native controls never invoke it.
                def graph(mode):
                    if mode == "no-controller": return {}
                    path = "/org/bluez/hci0"
                    prop = lambda typ, val: {"type": typ, "data": val}
                    return {path: {"org.bluez.Adapter1": {"Powered": prop("b", mode == "on")}},
                            path + "/dev_00": {"org.bluez.Device1": {"Adapter": prop("o",path),
                                "Address": prop("s","00:00:00:00:00:01"), "Alias": prop("s","Test phones"),
                                "Connected": prop("b",True)}, "org.bluez.Battery1": {"Percentage": prop("y",0)}}}
                for state in ("on","off","no-controller"):
                    (home/(state+".json")).write_text(json.dumps({"data": [graph(state)]}))
                stub("busctl", '''mode=$(cat "$MODE")
case "$*" in
  *NameHasOwner*) case "$mode" in missing-service|service-offline) echo "b false";; bus-unavailable) exit 1;; *) echo "b true";; esac;;
  *"--auto-start=no"*"GetManagedObjects") echo snapshot >> "$TRACE"; cat "$HOME/$mode.json";;
  *) exit 99;; esac''')
                stub("systemctl", '[ "$(cat "$MODE")" = missing-service ] && echo not-found || echo loaded')
                mode = home / "mode"
                log = home / "calls"
                mode.write_text("missing-tool")
                env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(cfg.parent), XDG_CACHE_HOME=str(home / "cache"),
                           XDG_STATE_HOME=str(home / "state"), XDG_DATA_HOME=str(home / "data"),
                           DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/no-system-bus", PATH=str(bins),
                           MODE=str(mode), TRACE=str(log), QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software")
                for key in ("QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"):
                    env.pop(key, None)
                qs = shutil.which("qs")
                args = [qs, "-p", str(cfg / "shell.qml")]
                stream = home / "run.log"
                with stream.open("w") as file:
                    proc = sp.Popen(args, env=env, cwd=home, stdout=file, stderr=file)
                    try:
                        def call(*args):
                            return sp.run([qs, "ipc", "-p", str(cfg / "shell.qml"), "call", "healthtest", *args],
                                          env=env, cwd=home, capture_output=True, timeout=4, text=True)
                        def get(state):
                            deadline = time.monotonic() + 6
                            while proc.poll() is None and time.monotonic() < deadline:
                                p = call("state")
                                if not p.returncode and p.stdout.strip().startswith("["):
                                    fields = json.loads(p.stdout)
                                    if fields[0] and fields[1] == state:
                                        return fields
                                time.sleep(.04)
                            self.fail(f"{state}: {stream.read_text()[-2500:]}")
                        initial = get("missing-tool")
                        self.assertIn("bluetoothctl is not on", initial[2])
                        self.assertTrue(initial[5])
                        self.assertIn("wpctl status" if wpctl else "optional wpctl", initial[6])
                        self.assertEqual(call("endpoints", "true").returncode, 0)
                        self.assertFalse(get("missing-tool")[5], "working devices never require a CLI")
                        stub("bluetoothctl", 'echo unexpected-bluetoothctl >> "$TRACE"; exit 99')
                        for state, hint in (("missing-service", "service is missing"), ("service-offline", "not running"),
                                            ("bus-unavailable", "system D-Bus"), ("no-controller", "no adapter"),
                                            ("on", "Bluetooth on"), ("off", "Bluetooth off"), ("unavailable", "Could not read")):
                            mode.write_text(state)
                            self.assertEqual(call("refresh").returncode, 0)
                            fields = get(state)
                            self.assertIn(hint, fields[2])
                            self.assertEqual(fields[3:5], [state in ("on","off"), state == "on"])
                            if state == "on":
                                self.assertEqual(len(fields[7]), 1)
                                self.assertEqual((fields[7][0]["name"], fields[7][0]["battery"]), ("Test phones", 0))
                            else:
                                self.assertEqual(fields[7], [])
                            if state in ("missing-service", "service-offline", "bus-unavailable"):
                                self.assertFalse(log.exists(), "must not D-Bus-activate a stopped service")
                        self.assertTrue(set(log.read_text().splitlines()) == {"snapshot"})
                    finally:
                        proc.terminate()
                        proc.wait(timeout=4)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
