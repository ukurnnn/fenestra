"""Use the shell's real OSD and bar, with synthetic input links and a failed Bluetooth command."""
import json
from pathlib import Path
import unittest
import os
import time
import test_bar_edges_ipc as bar


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland")
class FeedbackTests(unittest.TestCase):
    def test_microphone_filters_bluetooth_failure_and_network_action(self):
        fixture = bar.BarEdgesTests()
        fixture.setUp()
        self.addCleanup(fixture.doCleanups)
        path = Path(fixture.shell)
        bar.inject(path, "import QtQuick\n", "import Quickshell.Services.Pipewire\n")
        bar.inject(path, "    id: rootShell\n", """
    IpcHandler {
        target: "testfeedback"
        function inputs(): string {
            const link = {source:{audio:{muted:false},isSink:false,isStream:false},
                          target:{isSink:false,isStream:true},state:PwLinkState.Active}
            const results = [MicrophoneActivity.live(link)]
            link.source.audio.muted = true
            results.push(MicrophoneActivity.live(link))
            link.source.audio.muted = false
            link.state = PwLinkState.Paused
            results.push(MicrophoneActivity.live(link))
            link.state = PwLinkState.Active
            link.source.isSink = true
            results.push(MicrophoneActivity.live(link))
            return JSON.stringify(results)
        }
        function failBluetooth(): void {
            BluetoothService.applyStatus("off", [])
            BluetoothService.togglePower()
        }
        function openSettings(): void { netRow.settingsRequested() }
        function hoverNetwork(): bool {
            const event = Qt.createQmlObject("import QtTest; TestEvent {}", mainPanel.contentItem)
            try { return event.mouseMove(netRow,netRow.width/2,netRow.height/2,0,Qt.NoButton,Qt.NoModifier) }
            finally { event.destroy() }
        }
        function result(): string { return osd.kind }
    }
""")
        with fixture.shell_session():
            def call(name):
                return fixture.call(name, target="testfeedback")
            self.assertEqual(json.loads(call("inputs")), [True, False, False, False])
            call("failBluetooth")
            bar.until(lambda: call("result"), lambda kind: kind == "error", "Bluetooth error OSD")
            self.assertEqual(call("hoverNetwork"), "true")
            time.sleep(.8)
            call("openSettings")
            self.assertEqual(fixture.call("current", target="controlcenter"), "network")
        self.assertNotRegex(fixture.log.read_text(), "TypeError|ReferenceError|Binding loop|WARN scene: @BarHint")
