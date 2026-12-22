"""Network popup UX and safe action routing through a private Wayland display."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display
from test_bar_popup_content_ipc import stub


HOOK = """
    property var netKey: null
    function netFind(node, name, ssid) {
        if (node?.visible && node.objectName === name && (!ssid || node.label?.includes(ssid))) return node
        for (const child of node?.children ?? []) {
            const found = netFind(child, name, ssid)
            if (found) return found
        }
        return null
    }
    IpcHandler {
        target: "networkqa"
        function input(): bool {
            try { rootShell.netKey = Qt.createQmlObject('import QtTest; TestEvent {}',networkPopup.contentItem) }
            catch (e) { return false }
            return !!rootShell.netKey
        }
        function tabOrder():string {
            const item = networkPopup.contentItem, names = []
            item.forceActiveFocus(Qt.TabFocusReason)
            for (let i=0; i<10; i++) {
                if (!rootShell.netKey.keyClick(Qt.Key_Tab,Qt.NoModifier,0)) break
                const focus = item.Window.window?.activeFocusItem
                if (focus?.objectName) names.push(focus.objectName)
            }
            return JSON.stringify(names)
        }
        function press(name:string, ssid:string):bool {
            const node = rootShell.netFind(networkPopup.contentItem,name,ssid)
            if (!node || !node.enabled) return false
            node.forceActiveFocus(Qt.TabFocusReason)
            return node.activeFocus && rootShell.netKey.keyClick(Qt.Key_Return,Qt.NoModifier,0)
        }
        function refresh():void {networkPopup.refresh()}
        function state():string {
            const n = networkPopup
            return JSON.stringify({visible:n.visible, known:n.statusKnown, type:n.connType, ssid:n.ssid,
                device:n.device, ip:n.ipAddr, radio:n.wifiEnabled, radioKnown:n.radioKnown, wlan:n.wirelessPresent,
                networks:n.wifiNetworks, nearby:n.nearby, traffic:n.trafficReady, idle:!n.scanning, error:n.actionError, connecting:n.connectingTo,
                heading:rootShell.netFind(n.contentItem,"networkConnectionName","")?.text ?? ""})
        }
        function samples():string {
            const n = networkPopup
            n.sampleTraffic("test-sampler",200,300,1000)
            const a = [n.trafficReady,n.rxHistory.length]
            n.sampleTraffic("test-sampler",200,600,2000)
            const b = [n.trafficReady,n.rxSpeed,n.txSpeed,n.rxHistory.length]
            n.sampleTraffic("new-sampler",100,500,3000)
            return JSON.stringify([a,b,[n.trafficReady,n.rxHistory.length]])
        }
    }
"""

NMCLI = r"""#!/usr/bin/env python3
from pathlib import Path
import json, os, sys
home = Path(os.environ["HOME"])
args = sys.argv[1:]
if "-f" in args:
    fields = args[args.index("-f") + 1]
    fixture = {"TYPE,STATE,DEVICE,CONNECTION":"devices", "WIFI":"radio",
               "IN-USE,SIGNAL,SSID,DEVICE":"cached", "IN-USE,SSID,SIGNAL,SECURITY,DEVICE":"aps"}.get(fields)
    if fixture and (home / fixture).exists(): print((home / fixture).read_text().rstrip("\n"))
else:
    with (home / "orders").open("a") as out: print(json.dumps(args), file=out)
    if args[:2] == ["radio","wifi"]: (home/"radio").write_text("disabled" if args[-1]=="off" else "enabled")
    elif (home/"reject").exists():
        import time
        time.sleep(.8)
        sys.exit(4)
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class NetworkPopupTests(unittest.TestCase):
    def setUp(self):
        fixture = self.live = display.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()  # rejects the user's real Wayland runtime/bus
        fixture.use_fixture_stream()
        display.inject(Path(fixture.shell), "    id: rootShell\n", HOOK)
        self.home = Path(fixture.env["HOME"])
        binary = self.home / "bin/nmcli"
        binary.unlink()  # the inherited test stub points at /bin/false
        binary.write_text(NMCLI)
        binary.chmod(0o755)
        stub(fixture.env, "ip", 'printf "%s\\n" "1: ethQA inet 192.0.2.14/24" "2: wlanQA inet 198.51.100.27/24"')
        stub(fixture.env, "nm-connection-editor", 'echo opened >> "$HOME/editor"')
        for key in ("orders", "devices", "radio", "aps", "cached"):
            (self.home / key).write_text("")

    def fixture(self, **kw):
        for key, value in kw.items():
            (self.home / key).write_text(value)

    def call(self, *args):
        return self.live.call(*args, target="networkqa")

    def state(self):
        return json.loads(self.call("state"))

    def wait(self, pred, name):
        return display.until(self.state, pred, name)

    def orders(self):
        return [json.loads(l) for l in (self.home / "orders").read_text().splitlines()]

    def test_connection_identity_dedup_empty_and_measured_traffic(self):
        aps = [r'*:Studio\: North:71:WPA3:wlanQA', r':Studio\: North:96:WPA3:wlanQA',
               ':Guest:16:WPA2:wlanQA', ':Guest:19:WPA2:wlanQA', ':Guest:32:--:wlanQA']
        aps += [f":Test{i}:10:WPA2:wlanQA" for i in range(13)]
        aps += [r':Late\\Arrival:98:WPA3:wlanQA']
        self.fixture(devices="wifi:connected:wlanQA:Saved profile alias", cached=r"*:71:Studio\: North:wlanQA",
                     radio="enabled", aps="\n".join(aps))
        with self.live.shell_session():
            self.live.call("toggle", target="networkpopup")
            data = self.wait(lambda s: s["known"] and len(s["networks"])==12, "completed nmcli data")
            self.assertEqual((data["heading"], data["ssid"], data["ip"]), ("Studio: North","Studio: North","198.51.100.27/24"))
            self.assertEqual(data["networks"][0]["signal"], 71, "connected AP wins over stronger same SSID/security")
            self.assertEqual([n["ssid"] for n in data["nearby"][:1]], [r"Late\Arrival"], "rank all results before limiting")
            self.assertEqual([(n["security"],n["signal"]) for n in data["nearby"] if n["ssid"]=="Guest"], [("--",32),("WPA2",19)])
            self.assertFalse(data["traffic"], "fake fixture NIC cannot yield a traffic rate")
            self.assertEqual(json.loads(self.call("samples")), [[False,0],[True,0,300,1],[False,0]])
            self.fixture(cached="", aps="")
            self.call("refresh")
            data = self.wait(lambda s:not s["networks"] and s["ssid"]=="","an unknown SSID is not its saved profile name")
            self.assertEqual(data["heading"], "Wi-Fi")
            self.fixture(devices="ethernet:connected:ethQA:Lab", cached="", aps="")
            self.call("refresh")
            data = self.wait(lambda s:s["type"]=="ethernet" and not s["networks"],"actual wired state")
            self.assertEqual((data["heading"],data["device"],data["ip"],data["wlan"]),("Ethernet","ethQA","192.0.2.14/24",False))
            self.fixture(devices="wifi:unavailable:wlanQA:--",radio="disabled")
            self.call("refresh")
            data = self.wait(lambda s:s["type"]=="none" and s["radioKnown"] and not s["radio"],"wireless off")
            self.assertIn(data["heading"], ("Wi-Fi выключен","Wi-Fi is off"))
            self.fixture(devices="",radio="")
            self.call("refresh")
            data = self.wait(lambda s:not s["known"],"NetworkManager service unavailable")
            self.assertIn(data["heading"], ("Нет данных","Status unavailable"))

    def test_keyboard_actions_use_named_wifi_not_ethernet(self):
        self.fixture(devices="ethernet:connected:ethQA:Lab\nwifi:connected:wlanQA:Guest",
                     cached="*:90:Guest:wlanQA",radio="enabled",
                     aps="*:Guest:90:WPA2:wlanQA\n:Harbour:75:WPA3:wlanQA")
        with self.live.shell_session():
            self.live.call("toggle",target="networkpopup")
            self.wait(lambda s:s["type"]=="ethernet" and len(s["nearby"])==2 and s["idle"],"wired primary plus live wireless adapter")
            if self.call("input") != "true":
                self.skipTest("requires Qt Quick TestEvent")
            order = json.loads(self.call("tabOrder"))
            self.assertIn("networkRadio", order)
            self.assertIn("networkAccessPoint", order)
            for name,ssid,expected in (
                ("networkAccessPoint","Guest",["device","disconnect","wlanQA"]),
                ("networkAccessPoint","Harbour",["dev","wifi","connect","Harbour","ifname","wlanQA"]),
                ("networkRadio","",["radio","wifi","off"]),
            ):
                display.until(lambda:self.call("press",name,ssid),lambda v:v=="true","Return on "+name)
                display.until(self.orders,lambda rows:expected in rows,"stub received "+str(expected))
            self.wait(lambda s:s["radioKnown"] and not s["radio"],"radio status confirmed by nmcli")
            self.assertNotIn(["device","disconnect","ethQA"],self.orders())
            self.call("press","networkRadio","")
            self.wait(lambda s:s["radio"], "radio enabled again")
            self.fixture(devices="wifi:connected:wlanQA:Guest")
            self.call("refresh")
            self.wait(lambda s:s["type"]=="wifi" and s["ssid"]=="Guest","current Wi-Fi card")
            n = len(self.orders())
            self.assertEqual(self.call("press","networkDisconnect",""), "true")
            display.until(self.orders,lambda rows:len(rows)>n and rows[-1]==["device","disconnect","wlanQA"],"explicit disconnect button")
            (self.home/"reject").touch()
            self.assertEqual(self.call("press","networkAccessPoint","Harbour"), "true")
            self.wait(lambda s:s["connecting"]=="Harbour", "connection has explicit pending state")
            self.wait(lambda s:bool(s["error"]) and not s["connecting"], "action failure is visible")
            display.until((self.home/"editor").exists, bool, "existing editor fallback (stub)")
