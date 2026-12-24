"""Network settings through the real loader, with synthetic network state and no nmcli actions."""
import itertools
import json
import os
from pathlib import Path
import subprocess
import time
import unittest

import test_bar_edges_ipc as display

HOOK = """
    property var qaNetCall: null
    property int qaNetRefresh: 0
    property var qaNetEvent: null
    function qaNetItem(item,name) {
        if (!item) return null
        if (item.objectName===name) return item
        for (const child of item.children ?? []) {
            const found=qaNetItem(child,name)
            if (found) return found
        }
        return null
    }
    IpcHandler {
        target: "networksettingsqa"
        function configure(style: string, mode: string, lang: string, scale: real): void {
            Theme.sheenEnabled=false; Theme.uiStyle=style; I18n.language=lang; FontConfig.setScale(scale)
            Theme.matugenColors=root.studioPaletteVariants[mode==="light" ? "catppuccin-latte" : "nord"]
        }
        function seed(state: string): void {
            root.qaNetCall=null
            root.netActionBusy=false; root.netPendingAction=""; root.netPendingSsid=""; root.netActionError=""
            root.netScanning=state==="scanning"
            root.netWifiEnabled=state!=="radio-off"
            root.netConnType=state==="active" || state==="unknown-security" ? "wifi" : state==="wired" ? "ethernet" : "none"
            root.netSsid=root.netConnType==="wifi" ? "Studio profile" : ""
            root.netSignal=state==="active" ? 83 : -1
            root.netDevice=root.netConnType==="wifi" ? "wlan-test0" : root.netConnType==="ethernet" ? "eth-test0" : ""
            root.netIpAddr=root.netConnType!=="none" ? "192.0.2.7/24" : ""
            root.netWifiNetworks=state==="active" ? [
                {ssid:"Studio access point",savedName:"Studio profile",inUse:true,saved:true,signal:83,security:"WPA2"},
                {ssid:"Synthetic wireless network with long name",savedName:"Office profile",inUse:false,saved:true,signal:62,security:"WPA3"},
                {ssid:"Guest network",inUse:false,saved:false,signal:27,security:"--"},
                {ssid:"Private network",inUse:false,saved:false,signal:12,security:"WPA2"}
            ] : []
        }
        function pending(on: bool): void {
            root.netActionBusy=on; root.netPendingAction=on?"up":""; root.netPendingSsid=on?"Office profile":""
        }
        function error(): void { root.netActionError="Synthetic connection failure with an explanatory error." }
        function status(): string {
            const p=root.activePage
            if (root.currentPage!=="network" || !p?.visible || p.width<1) return "{}"
            const nav=p.gridNavigation
            const find=n=>root.qaNetItem(p,n)
            const fits=(child,parent)=>{
                const r=child.mapToItem(parent,0,0,child.width,child.height)
                return r.x>=-1 && r.y>=-1 && r.x+r.width<=parent.width+1 && r.y+r.height<=parent.height+1
            }
            const controls=[]
            for (let i=0;i<nav.count;i++) {
                const item=nav.itemAt(i)
                if (!item?.objectName) continue
                const r=item.mapToItem(p,0,0,item.width,item.height)
                const labels=[]
                function visit(child) {
                    if (child instanceof Text && child.visible) labels.push({text:child.text,fit:fits(child,item),truncated:child.truncated,lines:child.lineCount})
                    for (const c of child.children ?? []) visit(c)
                }
                visit(item)
                controls.push({name:item.objectName,index:i,enabled:item.enabled,fit:r.x>=-1&&r.x+r.width<=p.width+1&&r.height>=30,
                    labels,action:item.actionText??""})
            }
            const text=n=>{ const item=find(n); return item?.visible ? item.text : "" }
            const metric=n=>{
                const item=find("network-current-"+n)
                if (!item?.visible) return []
                return item.children.filter(c=>c instanceof Text).map(c=>c.text)
            }
            return JSON.stringify({style:Theme.renderStyle,light:Theme.bg.hslLightness>.5,scale:FontConfig.scale,lang:I18n.language,
                title:text("network-current-title"),state:text("network-current-state"),signal:metric("signal"),security:metric("security"),
                iface:metric("interface"),address:metric("address"),operation:text("network-operation"),
                controls,call:root.qaNetCall,refresh:root.qaNetRefresh,error:root.netActionError,
                dialog:root.wifiDialogOpen,dialogMode:root.wifiDialogMode,dialogSsid:root.wifiDialogSsid})
        }
        function focusControl(name: string): bool {
            const nav=root.activePage.gridNavigation
            for (let i=0;i<nav.count;i++) {
                if (nav.itemAt(i)?.objectName===name) {
                    root.navZone="content"; root.contentFocusIndex=i
                    keyHandler.forceActiveFocus(Qt.TabFocusReason)
                    return nav.itemAt(i).objectName===name
                }
            }
            return false
        }
        function enter(): bool {
            if (!root.qaNetEvent) root.qaNetEvent=Qt.createQmlObject("import QtTest; TestEvent {}",root.contentItem)
            return root.qaNetEvent.keyClick(Qt.Key_Return,Qt.NoModifier,0)
        }
        function closeDialog(): void { root.closeWifiDialog() }
        function menuVisible(): bool { return !!root.networkPopup?.visible }
        function closeMenu(): void { if (root.networkPopup) root.networkPopup.visible=false }
        function scroll(action: bool): void {
            root.navZone="sidebar"
            const p=root.activePage
            const target=root.qaNetItem(p,"cc-wifi-network-0")
            p.contentY=action && target ? Math.max(0,Math.min(target.mapToItem(p.contentItem,0,0).y-10,p.contentHeight-p.height)) : 0
        }
    }
"""

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class NetworkSettingsPolish(unittest.TestCase):
    def test_network_routes_and_layout(self):
        fixture=display.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        fixture.use_fixture_stream()
        shell=Path(fixture.shell).parent
        cc=shell/"ControlCenter.qml"
        source=cc.read_text()
        refresh="netStatusProc.running = true\n        netScanProc.running = true\n        root.netScanning = true"
        self.assertIn(refresh,source)
        source=source.replace(refresh,"root.qaNetRefresh++; root.netScanning = false")
        marker="function runNetAction(kind, ssid, password, hidden) {"
        self.assertIn(marker,source)
        source=source.replace(marker,marker+"\n        root.qaNetCall={kind,ssid,hidden}; return",1)
        cc.write_text(source)
        display.inject(cc,"    id: root\n",HOOK)
        out=os.getenv("FENESTRA_NETWORK_SETTINGS_FRAMES")
        if out:
            Path(out).mkdir(parents=True,exist_ok=True)
        def call(*args): return fixture.call(*args,target="networksettingsqa")
        def state(): return json.loads(call("status"))
        def read(predicate,label):
            return display.until(state,predicate,label)
        def press(name):
            self.assertEqual(call("focusControl",name),"true",name)
            self.assertEqual(call("enter"),"true",name)
        def frame(name,rows=False):
            if out:
                call("scroll",str(rows).lower())
                time.sleep(.15)
                subprocess.run(["grim",str(Path(out)/(name+".png"))],env=fixture.env,check=True,timeout=8)
        with fixture.shell_session():
            fixture.call("open","network",target="controlcenter")
            display.until(lambda: fixture.call("pageReady","network"),lambda s:s=="true","network settings")
            expected={"network-refresh","network-open-menu","network-forget","network-hidden",*(f"cc-wifi-network-{i}" for i in range(4))}
            for style,mode,lang,scale in itertools.product(("classic","material","glass"),("light","dark"),("ru","en"),(1,1.5)):
                name=f"{style}-{mode}-{lang}-{scale}"
                call("configure",style,mode,lang,str(scale)); call("seed","active")
                def settled(s):
                    rows=s.get("controls",[])
                    return (s.get("style"),s.get("light"),s.get("lang"),s.get("scale"))==(style,mode=="light",lang,scale) and {i["name"] for i in rows}==expected and len(rows)==len(expected) and all(i["fit"] and all(t["fit"] and not t["truncated"] and (t["text"] != i["action"] or t["lines"] == 1) for t in i["labels"]) for i in rows)
                s=read(settled,name)
                self.assertEqual(s["title"],"Studio access point")
                self.assertIn("83%",s["signal"][-1])
                self.assertEqual(s["security"][-1],"WPA2")
                self.assertEqual(s["iface"][-1],"wlan-test0")
                self.assertEqual(s["address"][-1],"192.0.2.7/24")
                labels={i["name"]:i for i in s["controls"]}
                self.assertEqual(labels["cc-wifi-network-0"]["action"],"Отключить" if lang=="ru" else "Disconnect")
                frame(name); frame(name+"-rows",True)
                call("pending","true")
                busy=read(lambda v: bool(v.get("operation")) and all(not i["enabled"] for i in v["controls"] if i["name"].startswith("cc-wifi-network-")),name+" pending")
                self.assertTrue(busy["operation"])
                call("pending","false")
                press("cc-wifi-network-1")
                read(lambda v:v.get("call")=={"kind":"up","ssid":"Office profile","hidden":False},name+" saved connect")
                press("cc-wifi-network-2")
                read(lambda v:v.get("call")=={"kind":"connect","ssid":"Guest network","hidden":False},name+" open connect")
                press("cc-wifi-network-3")
                read(lambda v:v.get("dialog") and v.get("dialogMode")=="password" and v.get("dialogSsid")=="Private network",name+" protected dialogue")
                call("closeDialog")
                press("cc-wifi-network-0")
                read(lambda v:v.get("call")=={"kind":"disconnect","ssid":"Studio profile","hidden":False},name+" disconnect")
                press("network-forget")
                read(lambda v:v.get("call")=={"kind":"forget","ssid":"Studio profile","hidden":False},name+" forget")
                press("network-hidden")
                read(lambda v:v.get("dialog") and v.get("dialogMode")=="hidden",name+" hidden dialog")
                call("closeDialog")
                call("error")
                read(lambda v: any(i["name"]=="network-dismiss-error" for i in v.get("controls",[])),name+" error visible")
                press("network-dismiss-error")
                read(lambda v:v.get("error")=="" and not any(i["name"]=="network-dismiss-error" for i in v.get("controls",[])),name+" error dismissed")
                call("seed","radio-off")
                off=read(lambda v:not any(i["name"].startswith("cc-wifi-network-") for i in v.get("controls",[])) and not v.get("signal") and v.get("state"),name+" radio disabled")
                self.assertFalse(next(i for i in off["controls"] if i["name"]=="network-hidden")["enabled"])
                call("seed","wired")
                wire=read(lambda v:v.get("title")=="Ethernet" and not v.get("security") and v.get("iface"),name+" wired")
                self.assertEqual(wire["iface"][-1],"eth-test0")
                call("seed","unknown-security")
                unknown=read(lambda v:v.get("title")=="Studio profile" and v.get("security"),name+" unknown")
                self.assertEqual(unknown["security"][-1],"Не определена" if lang=="ru" else "Unknown")
                self.assertEqual(unknown["signal"][-1],"Нет данных" if lang=="ru" else "Unavailable")
            # Exercise the two explicit commands and scanner state once: these
            # routes are independent of palette/language.
            call("seed","scanning")
            scanning=read(lambda v:v.get("state")=="Scanning…" and not any(i["name"].startswith("cc-wifi-network-") for i in v.get("controls",[])), "scanner state")
            self.assertFalse(next(i for i in scanning["controls"] if i["name"]=="network-refresh")["enabled"])
            call("seed","active")
            ready=read(lambda v:any(i["name"]=="network-refresh" and i["enabled"] for i in v.get("controls",[])), "refresh ready")
            press("network-refresh")
            read(lambda v:v.get("refresh",0)>ready["refresh"],"refresh command")
            press("network-open-menu")
            display.until(lambda:call("menuVisible"),lambda v:v=="true","network popup opened")
            call("closeMenu")
        self.assertNotRegex(fixture.log.read_text(),r"CCNetworkPage.*?(TypeError|ReferenceError|Binding loop)")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
