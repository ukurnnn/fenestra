"""Measure network reads through the real bar on an isolated compositor."""
import json
import os
from pathlib import Path
import time
import unittest

import test_bar_edges_ipc as display

HOOK = """
    IpcHandler {
        target: "testnetworkbar"
        function enableProbe(): bool {
            // The CI Wayland image needn't ship NetworkManager. Exercise the
            // real indicator process with the deterministic PATH fixture.
            if (!Dependencies.ready) return false
            Dependencies.found = Object.assign({}, Dependencies.found, {nmcli:true})
            return true
        }
        function panel(enabled: bool): void { BarConfig.setEnabled(enabled) }
        function glyph(): string { return netRow.icon }
        function paintedLabels(): string {
            const values = []
            function visit(node) {
                if (!node || !node.visible) return
                if (node instanceof Text) values.push(node.text)
                else for (const child of node.children) visit(child)
            }
            visit(BarConfig.vertical ? sideRailLoader.item?.itemFor("network") : mainPanel.moduleItems.network)
            return JSON.stringify(values)
        }
        function state(): string {
            return JSON.stringify([netRow.monitoring, netRow.connType, netRow.ssid, netRow.signal,
                                   sideRailLoader.item?.itemFor("network")?.detail ?? ""])
        }
    }
"""

# Accept the previous and current argument layouts for a comparable instrumented
# run of either revision. Count only probes from this module, not the CC page.
NMCLI = r"""#!/bin/sh
case "$*" in
"-t -f TYPE,STATE,DEVICE,CONNECTION device status")
  printf 'device\n' >> "$HOME/requests"
  cat "$HOME/devices";;
"-t -f TYPE,CONNECTION,STATE device")
  printf 'device\n' >> "$HOME/requests"
  case "$(cat "$HOME/devices")" in
    *ethernet:connected*) printf 'ethernet:Wired:connected\n';;
    *wifi:connected*) printf 'wifi:Coffee:connected\n';;
  esac;;
"-t -f IN-USE,SIGNAL dev wifi")
  printf 'wifi auto\n' >> "$HOME/requests"
  cat "$HOME/aps";;
"-t -f IN-USE,SIGNAL device wifi list ifname wlan0 --rescan no")
  printf 'wifi cached\n' >> "$HOME/requests"
  cat "$HOME/aps";;
*) exit 1;;
esac
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class NetworkIndicatorTests(unittest.TestCase):
    def test_device_queries_follow_visible_module_and_use_cached_wifi_only(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        display.inject(Path(shell.shell), "    id: rootShell\n", HOOK)
        home = Path(shell.env["HOME"])
        binary = home / "bin/nmcli"
        binary.unlink()  # replace the temporary fixture's /bin/false symlink, never overwrite the target
        binary.write_text(NMCLI)
        binary.chmod(0o755)
        devices, aps, requests = (home / key for key in ("devices", "aps", "requests"))
        requests.write_text("")
        devices.write_text("ethernet:connected:enp1s0:Wired\n")
        aps.write_text(":91\n*:65\n")
        def call(*args):
            return shell.call(*args, target="testnetworkbar")
        def state():
            return json.loads(call("state"))

        with shell.shell_session():
            display.until(lambda: call("enableProbe"), lambda r: r == "true", "dependency probe")
            display.until(state, lambda s: s[:2] == [True, "ethernet"], "Ethernet on initial bar")
            shell.call("hideModule", "network", "true")
            display.until(state, lambda s: not s[0], "hidden network module")
            requests.write_text("")
            # Package manager and polling suite stay stubbed; only the real
            # bar setting changes a condition for starting the status probe.
            devices.write_text("wifi:disconnected:wlan0:\n")
            shell.call("hideModule", "network", "false")
            display.until(state, lambda s: s[:2] == [True, "none"], "offline sample")
            self.assertEqual(requests.read_text().splitlines(), ["device"])
            shell.call("hideModule", "network", "true")
            requests.write_text("")
            devices.write_text(r"wifi:connected:wlan0:Coffee\:North\\A" + "\n")
            shell.call("configure", "left", "1")
            self.assertFalse(state()[0])
            time.sleep(3.2)  # a whole normal sampling interval while hidden
            self.assertEqual(requests.read_text(), "")
            shell.call("hideModule", "network", "false")
            display.until(state, lambda s: s == [True, "wifi", "Coffee:North\\A", 65, ""],
                          "fresh Wi-Fi strength without a numeric rail label")
            self.assertEqual(requests.read_text().splitlines(), ["device", "wifi cached"])
            for edge in ("left", "right", "bottom", "top"):
                shell.call("configure", edge, "1")
                def network_label():
                    return json.loads(call("paintedLabels"))
                labels = display.until(network_label, lambda x: call("glyph") in x, "painted network icon")
                self.assertNotIn("65%", labels, edge)
            previous = call("glyph")
            aps.write_text("*:20\n")
            display.until(state, lambda s: s[3] == 20, "sample weaker signal")
            self.assertNotEqual(call("glyph"), previous, "a different strength must change the glyph")
            self.assertNotIn("20%", network_label())
            call("panel", "false")
            display.until(state, lambda s: not s[0], "hidden bar")
            requests.write_text("")
            devices.write_text("ethernet:connected:enp1s0:Lab\n")
            call("panel", "true")
            display.until(state, lambda s: s[:4] == [True, "ethernet", "", -1], "Ethernet on reconnect")
            self.assertEqual(requests.read_text().splitlines(), ["device"])


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
