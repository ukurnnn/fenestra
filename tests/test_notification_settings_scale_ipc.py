"""Actual Control Center, isolated Wayland, real DND rules and synthetic notification actions."""
import itertools
import collections
import json
import os
from pathlib import Path
import subprocess
import time
import unittest

import test_bar_edges_ipc as display

HOOK = """
    IpcHandler {
        target: "notifsettingsqa"
        function configure(style: string, lang: string, scale: real): void {
            Theme.sheenEnabled=false; Theme.uiStyle=style; I18n.language=lang; FontConfig.setScale(scale)
        }
        function scenario(name: string): void {
            NotificationService.setScheduleEnabled(false)
            NotificationService.focusRules=[]
            NotificationService.setManualDnd(false)
            if (name==="schedule") {
                const now=new Date()
                const start=new Date(now.getTime()-60*60*1000)
                const end=new Date(now.getTime()+60*60*1000)
                const hhmm=d=>Qt.formatDateTime(d,"HH:mm")
                NotificationService.setScheduleRange(hhmm(start),hhmm(end))
                NotificationService.setScheduleEnabled(true)
            } else if (name==="focus") {
                NotificationService.editRule(null,"monitor",Quickshell.screens[0].name,"dnd",true)
            }
        }
        function seed(): void {
            NotificationService.dismissAll()
            const labels=I18n.language==="ru" ? ["Ответить позже","Отметить прочитанным","Открыть сообщение","Перейти к задаче","Скопировать ссылку"]
                : ["Reply later","Mark as read","Open message","Go to the task","Copy link"]
            NotificationService.addNotification({
                appName:"Synthetic inbox", summary:"Example notification for layout", body:"Actions are local test doubles.",
                actions:labels.map((text,i)=>({text, identifier:"qa-"+i,invoke:()=>{}}))
            })
        }
        function pressDnd(): void { root.activePage.gridNavigation.itemAt(0).activate() }
        function dnd(): string {
            const p=root.activePage
            if (root.currentPage!=="notifications" || !p.visible) return "{}"
            const tile=p.gridNavigation.itemAt(0)
            return JSON.stringify({effective:NotificationService.dnd,manual:NotificationService.manualDnd,
                schedule:NotificationService.scheduleActive,focus:NotificationService.focusReason,
                title:tile.text,active:tile.active,summary:p.dndSourceSummary})
        }
        function geometry(): string {
            const p=root.activePage
            if (root.currentPage!=="notifications" || !p?.visible || p.width<1) return "{}"
            const nav=p.gridNavigation, grid=nav.groups[0], schedule=nav.groups[1][0]
            const rect=item=>item.mapToItem(p.contentItem,0,0,item.width,item.height)
            const fits=(child,parent)=>{
                const r=child.mapToItem(parent,0,0,child.width,child.height)
                return r.x>=-1 && r.y>=-1 && r.x+r.width<=parent.width+1 && r.y+r.height<=parent.height+1
            }
            const tiles=[]
            for (let i=0;i<4;i++) {
                const tile=grid.itemAt(i)
                if (!tile || tile.width<1 || tile.height<1) return "{}"
                // Inspect the rendered presentation, not the hidden stacked Column.
                const descendants=(item)=>item.visible
                    ? [item].concat(...item.children.map(descendants)) : []
                const content=tile.inlineContent
                    ? tile.children.find(c=>c instanceof Loader && c.visible && c.item)?.item
                    : tile.children.find(c=>c instanceof Column && c.visible)
                const texts=content ? descendants(content).filter(c=>c instanceof Text) : []
                const label=texts.find(c=>c.text===tile.text)
                const detail=texts.find(c=>c.text===tile.subtext)
                const valid=!!content && !!label && (!!detail || !tile.subtext)
                    && fits(content,tile) && texts.every(c=>fits(c,tile) && !c.truncated)
                const r=rect(tile)
                const screenRect=item=>{
                    const q=item.mapToItem(root.contentItem,0,0,item.width,item.height)
                    return [q.x,q.y,q.width,q.height]
                }
                tiles.push({fit:valid,bottom:r.y+r.height,screen:screenRect(tile),
                    label:label ? screenRect(label) : []})
            }
            const actions=[]
            for (let i=0;i<nav.count;i++) {
                const item=nav.itemAt(i)
                if (!item?.objectName?.startsWith("cc-notif-action-")) continue
                const label=item.children.find(c=>c instanceof Text)
                const box=rect(item), row=nav.rows.find(r=>i>=r.first && i<r.first+r.size)
                actions.push({fit:!!label && !label.truncated && fits(label,item),y:box.y,x:box.x,
                    width:box.width,row:row.first,columns:row.group.columns})
            }
            const match=actions.every(a=>actions.every(b=>(a.row===b.row)===(Math.abs(a.y-b.y)<1)))
            return JSON.stringify({tiles,columns:grid.columns,scheduleTop:rect(schedule).y,actions,match,
                style:Theme.renderStyle,scale:FontConfig.scale,lang:I18n.language})
        }
        function output(): string { return root.screen.name }
        function scroll(toActions: bool): void {
            const p=root.activePage, nav=p.gridNavigation
            root.navZone="sidebar"
            if (!toActions) { p.contentY=0; return }
            for (let i=0;i<nav.count;i++) {
                const item=nav.itemAt(i)
                if (!item?.objectName?.startsWith("cc-notif-action-")) continue
                const y=item.mapToItem(p.contentItem,0,0).y
                p.contentY=Math.max(0,Math.min(y-p.height/2,p.contentHeight-p.height)); return
            }
        }
    }
"""

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class NotificationSettingsScale(unittest.TestCase):
    def test_scale_actions_and_effective_dnd(self):
        session=display.BarEdgesTests("runTest")
        self.addCleanup(session.doCleanups)
        session.setUp()
        session.use_fixture_stream()
        shell=Path(session.shell).parent
        display.inject(shell/"ControlCenter.qml","    id: root\n",HOOK)
        out=os.getenv("FENESTRA_NOTIF_SETTINGS_FRAMES")
        if out:
            Path(out).mkdir(parents=True,exist_ok=True)
        def call(*args):
            return session.call(*args,target="notifsettingsqa")
        def snap(name,actions=False,pixels=False):
            if out:
                call("scroll",str(actions).lower())
                # A Flickable content-position change and the compositor's
                # presented image settle on subsequent frames.
                time.sleep(.15)
                current=json.loads(call("geometry"))
                file=Path(out)/(name+".png")
                subprocess.run(["grim","-s","1","-o",call("output"),str(file)],env=session.env,check=True,timeout=8)
                if pixels and not actions:
                    # Contrast measured against rendered pixels, not QML alpha/RGB.
                    from PIL import Image
                    from test_controls import luminance
                    with Image.open(file) as img:
                        img=img.convert("RGB")
                        for tile in current["tiles"]:
                            x,y,w,h=tile["screen"]
                            lx,ly,lw,lh=tile["label"]
                            background=img.crop((round(x+w*.16),round(y+h*.12),
                                                 round(x+w*.30),round(y+h*.22)))
                            bg=collections.Counter(background.get_flattened_data() if hasattr(background,"get_flattened_data") else background.getdata()).most_common(1)[0][0]
                            fg=img.crop((round(lx),round(ly),round(lx+lw),round(ly+lh)))
                            contrasts=[]
                            for pixel,count in collections.Counter(fg.get_flattened_data() if hasattr(fg,"get_flattened_data") else fg.getdata()).items():
                                a,b=sorted((luminance(bg),luminance(pixel)))
                                if count>=2:
                                    contrasts.append((b+.05)/(a+.05))
                            self.assertGreaterEqual(max(contrasts,default=0),4.3,(name,tile))
        with session.shell_session():
            session.call("open","notifications",target="controlcenter")
            display.until(lambda: session.call("pageReady","notifications"),lambda s:s=="true","notifications page")
            for style,lang,scale in itertools.product(("classic","material","glass"),("ru","en"),(1,1.5)):
                name=f"{style}-{lang}-{scale}"
                with self.subTest(case=name):
                    call("configure",style,lang,str(scale))
                    call("scenario","schedule")
                    def dnd():
                        return json.loads(call("dnd"))
                    scheduled=display.until(dnd,lambda v:v.get("schedule") and v.get("effective") and not v.get("manual"),"scheduled state")
                    self.assertFalse(scheduled["active"])
                    self.assertIn("расписание" if lang=="ru" else "schedule",scheduled["summary"])
                    call("pressDnd")
                    manual=display.until(dnd,lambda v:v.get("manual") and v.get("effective") and v.get("schedule"),"enable manual on schedule")
                    self.assertTrue(manual["active"])
                    call("pressDnd")
                    display.until(dnd,lambda v: v.get("effective") and v.get("schedule") and not v.get("manual"),"disable manual on schedule")
                    call("scenario","focus")
                    focused=display.until(dnd,lambda v:v.get("focus") and v.get("effective") and not v.get("manual"),"focus state")
                    self.assertFalse(focused["active"])
                    self.assertIn("фокус" if lang=="ru" else "focus",focused["summary"])
                    call("pressDnd")
                    display.until(dnd,lambda v:v.get("manual") and v.get("focus") and v.get("effective"),"enable manual on focus")
                    call("pressDnd")
                    display.until(dnd,lambda v:not v.get("manual") and v.get("focus") and v.get("effective"),"disable manual on focus")
                    call("seed")
                    def settled():
                        return json.loads(call("geometry"))
                    s=display.until(settled,lambda d:len(d.get("actions",[]))==5 and len(d.get("tiles",[]))==4
                        and all(t["fit"] for t in d["tiles"]) and all(a["fit"] for a in d["actions"]) and d["match"],
                        "fit all quick tiles and action rows")
                    self.assertEqual((s["style"],s["lang"],s["scale"]),(style,lang,scale))
                    self.assertTrue(all(t["bottom"]<=s["scheduleTop"] for t in s["tiles"]))
                    if scale==1.5:
                        self.assertEqual(s["columns"],2)
                    snap(name,pixels=scale==1.5)
                    snap(name+"-actions",True)
            call("scenario","off")
            display.until(dnd,lambda v:not v.get("effective") and not v.get("manual"),"DND off")
        self.assertNotRegex(session.log.read_text(),r"CCNotificationsPage.*?(TypeError|ReferenceError|Binding loop)")
