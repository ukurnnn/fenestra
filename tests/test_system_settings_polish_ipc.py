"""Actual Control Center loader using only synthetic device data in a disposable session."""
import itertools
import json
import os
from pathlib import Path
import subprocess
import unittest

import test_bar_edges_ipc as display

HOOK = """
    IpcHandler {
        target: "syssettingsqa"
        function configure(style: string, mode: string, scale: real, lang: string): void {
            Theme.sheenEnabled=false; Theme.uiStyle=style; FontConfig.setScale(scale); I18n.language=lang
            Theme.matugenColors=root.studioPaletteVariants[mode === "light" ? "catppuccin-latte" : "nord"]
        }
        function bluetooth(state: string): void {
            BluetoothService.applyStatus(state, state === "on" ? [
                {name:"Studio headphones with exceptionally long name", mac:"02:00:00:00:00:01", connected:true, paired:true, battery:84},
                {name:"Wireless controller", mac:"02:00:00:00:00:02", connected:false, paired:true,battery:-1},
                {name:"Mechanical keyboard",mac:"02:00:00:00:00:03",connected:false,paired:false,battery:-1}
            ] : [])
        }
        function wifi(): void {
            root.netConnType="wifi"; root.netSsid="Studio access point"; root.netSignal=84
            root.netWifiNetworks=[
                {ssid:"Studio access point",signal:84,security:"WPA2",inUse:true},
                {ssid:"Another very long synthetic network name",signal:44,security:"WPA3",inUse:false},
                {ssid:"Guest network",signal:19,security:"--",inUse:false}]
            root.netScanning=false
        }
        function check(route: string): string {
            const p=root.activePage
            if (root.currentPage !== route || !p?.visible || !p.gridNavigation || p.width<1) return "{}"
            const nav=p.gridNavigation
            const items=[]
            for (let i=0;i<nav.count;i++) {
                const item=nav.itemAt(i)
                if (!item || !item.objectName.startsWith("cc-")) continue
                const box=item.mapToItem(p, 0, 0, item.width, item.height)
                items.push({name:item.objectName, enabled:item.enabled, x:box.x,w:box.width,h:box.height,
                    fit:box.x>=-1 && box.x+box.width<=p.width+1 && box.height>=30})
            }
            return JSON.stringify({style:Theme.renderStyle, scale:FontConfig.scale, light:Theme.bg.hslLightness > .5, route, items,
                width:p.width, contentHeight:p.contentHeight, language:I18n.language})
        }
        function pageVisualCheck(route: string): string {
            const p=root.activePage
            if (root.currentPage !== route || !p?.visible) return "{}"
            const find=(item,name)=>{
                if (item.objectName===name) return item
                for (const child of item.children ?? []) {
                    const found=find(child,name)
                    if (found) return found
                }
                return null
            }
            if (route==="audio") {
                const hero=find(p,"cc-media"), label=find(p,"cc-media-title")
                if (!hero || !label || hero.width<10) return "{}"
                const ratio=(a,b)=>{
                    const x=Theme.luminance(a), y=Theme.luminance(b)
                    return (Math.max(x,y)+.05)/(Math.min(x,y)+.05)
                }
                return JSON.stringify({contrast:ratio(label.color,hero.color), opacity:hero.color.a})
            }
            if (route==="power") {
                const grid=p.gridNavigation.groups[0]
                if (grid.count!==5) return "{}"
                let fit=true
                for (let i=0;i<grid.count;i++) {
                    const tile=grid.itemAt(i)
                    if (!tile || tile.height<1) return "{}"
                    for (const row of tile.children) {
                        if (!(row instanceof Column)) continue
                        for (const label of row.children) {
                            if (!(label instanceof Text) || !label.visible) continue
                            const box=label.mapToItem(tile,0,0,label.width,label.height)
                            fit=fit && box.x>=-1 && box.x+box.width<=tile.width+1 && box.y>=-1 && box.y+box.height<=tile.height+1
                        }
                    }
                }
                return JSON.stringify({fit})
            }
            return "{}"
        }
        function tryDisabledBluetooth(): bool {
            const nav=root.activePage?.gridNavigation
            if (!nav || root.currentPage!=="bluetooth") return false
            nav.itemAt(0).activate()
            nav.itemAt(1).activate()
            return !BluetoothService.busy && !BluetoothService.scanning
        }
    }
"""

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class SystemSettingsPolish(unittest.TestCase):
    def test_device_rows_and_shortcuts(self):
        fixture=display.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        fixture.use_fixture_stream()
        shell=Path(fixture.shell).parent
        fixture.env["PIPEWIRE_RUNTIME_DIR"]=str(shell/"absent-private-pipewire")
        fixture.env["PULSE_SERVER"]="unix:"+str(shell/"absent-private-pulse")
        # No device commands or access to the login compositor or D-Bus.
        bt=shell/"BluetoothService.qml"
        bt.write_text(bt.read_text().replace("function refresh() { if (!detectProc.running) detectProc.running = true }",
                                             "function refresh() {}"))
        cc=shell/"ControlCenter.qml"
        cc.write_text(cc.read_text().replace("netStatusProc.running = true\n        netScanProc.running = true\n        root.netScanning = true","root.netScanning = false"))
        display.inject(cc,"    id: root\n",HOOK)
        out=os.getenv("FENESTRA_SYSSETTINGS_FRAMES")
        if out:
            Path(out).mkdir(parents=True, exist_ok=True)
        def page(route):
            fixture.call("open",route,target="controlcenter")
            display.until(lambda: fixture.call("pageReady",route),lambda s:s=="true",f"{name}: {route} ready")
        def call(*args):
            return fixture.call(*args,target="syssettingsqa")
        def state(route, expected):
            # The page contract is a set of named controls, not a count of
            # every cc-* object (new stable action IDs changed that count).
            # All named objects still have to appear once and fit the page.
            expected = set(expected)
            def complete(data):
                items = data.get("items", [])
                names = [item["name"] for item in items]
                return len(names) == len(expected) and set(names) == expected and all(item["fit"] for item in items)
            return display.until(lambda: json.loads(call("check",route)), complete,
                                 f"{name}: geometry {route}; expected controls {sorted(expected)}")
        bluetooth_controls = {"cc-bt-power", "cc-bt-scan", "cc-bt-refresh"}
        bluetooth_devices = {f"cc-bt-device-{i}" for i in range(3)}
        wifi_controls = {f"cc-wifi-network-{i}" for i in range(3)}
        general_controls = {"cc-general-layout", *(f"cc-general-shortcut-{i}" for i in range(6)),
                            *(f"cc-general-settings-{action}" for action in ("export", "import", "reset"))}
        def frame(name):
            if out:
                subprocess.run(["grim",str(Path(out)/(name+".png"))],env=fixture.env,check=True,timeout=8)
        with fixture.shell_session():
            for style,mode,scale in itertools.product(("classic","material","glass"),("light","dark"),(1,1.5)):
                name=f"{style}-{mode}-{scale}"
                # Fail at the first broken fixture/geometry with its full state.
                call("configure",style,mode,str(scale),"ru" if scale==1.5 else "en")
                page("bluetooth")
                call("bluetooth","on")
                check=state("bluetooth",bluetooth_controls | bluetooth_devices)
                self.assertTrue(all(i["enabled"] for i in check["items"]),check)
                self.assertEqual((check["style"],check["scale"],check["light"]),(style,scale,mode=="light"),f"{name}: {check}")
                frame(name+"-bluetooth")
                call("bluetooth","off")
                check=state("bluetooth",bluetooth_controls)
                self.assertEqual({i["name"]:i["enabled"] for i in check["items"]},
                                 {"cc-bt-power":True,"cc-bt-scan":False,"cc-bt-refresh":True},f"{name}: {check}")
                call("bluetooth","no-controller")
                check=state("bluetooth",bluetooth_controls)
                self.assertEqual({i["name"]:i["enabled"] for i in check["items"]},
                                 {"cc-bt-power":False,"cc-bt-scan":False,"cc-bt-refresh":True},f"{name}: {check}")
                self.assertEqual(call("tryDisabledBluetooth"),"true")
                page("network")
                call("wifi")
                check=state("network",wifi_controls)
                self.assertTrue(all(i["w"] > .95*check["width"] for i in check["items"]),check)
                frame(name+"-wifi")
                page("general")
                check=state("general",general_controls)
                frame(name+"-general")
                page("audio")
                visual=display.until(lambda: json.loads(call("pageVisualCheck","audio")),
                                     lambda obj: obj.get("contrast",0)>=4.5 and obj.get("opacity",0)>=.99,
                                     f"{name}: readable media on opaque surface")
                frame(name+"-audio")
                page("power")
                display.until(lambda: json.loads(call("pageVisualCheck","power")),
                              lambda obj: obj.get("fit") is True,f"{name}: power labels fit")
                frame(name+"-power")
            fixture.call("open","display",target="controlcenter")
            display.until(lambda: json.loads(call("check","display")),
                          lambda data: data.get("route")=="display" and data.get("contentHeight",0)>0,
                          "Display opens without a brightness device")
        self.assertNotRegex(fixture.log.read_text(),r"(CCBluetoothPage|CCNetworkPage|CCGeneralPage|CCDisplayPage).*?(TypeError|ReferenceError|Binding loop)")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
