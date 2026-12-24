"""Dock app selection in the production Control Center, isolated from the login session."""
import json
import os
from itertools import product
from pathlib import Path
import unittest

import test_bar_edges_ipc as display

PICKER = """
    function testState() {
        return { order: orderView, search: search.text, editing: search.activeFocus, cols: catalogGrid.columns,
                 catalog: catalog.map(a=>String(a.id)), names: catalog.map(a=>String(a.name)),
                 pins: pins.map(a=>String(a.id)), saved: DockConfig.pinnedApps,
                 firstActive: catalogGrid.itemAt(0)?.pinned || false,
                 size: catalogGrid.count ? [catalogGrid.itemAt(0).width,catalogGrid.itemAt(0).height] : [],
                 rowSize: pinRows.count ? [pinRows.itemAt(0).removeButton.width,pinRows.itemAt(0).removeButton.height] : [],
                 empty: emptyText.visible, filterPlaceholder: search.placeholderText,
                 style: Theme.renderStyle, language: I18n.language, scale: FontConfig.scale,
                 fits: !!catalogGrid.itemAt(0) && catalogGrid.itemAt(0).width > 0
                     && catalogGrid.itemAt(0).width <= picker.width && catalogGrid.itemAt(0).height >= 40,
                 rendered: catalogGrid.count, hasMore: more.visible }
    }
    function testControl(key) {
        if (key === "search") return search
        if (key === "clear") return clearAction
        if (key === "more") return more
        if (key === "order") return orderTab
        if (key === "catalog") return catalogTab
        if (key.startsWith("entry:")) {
            const i = catalog.findIndex(a => DockConfig.canonicalPin(a.id) === key.slice(6))
            return i < 0 ? null : catalogGrid.itemAt(i)
        }
        const parts = key.split(":"), index = pins.findIndex(a=> DockConfig.canonicalPin(a.id) === parts[1])
        const row = pinRows.itemAt(index)
        return row ? ({up:row.earlier, down:row.later, remove:row.removeButton})[parts[0]] : null
    }
"""
SHELL = """
    property var dockTestEvent: null
    IpcHandler {
        target: "testdockpicker"
        function init(): void {
            rootShell.dockTestEvent = Qt.createQmlObject("import QtTest; TestEvent {}", controlCenter.contentItem)
            controlCenter.openFrom(null, "dock")
        }
        function state(): string {
            const page = controlCenter.activePage
            return JSON.stringify(page?.testPicker ? page.testPicker.testState() : {})
        }
        function click(key: string): bool {
            const p = controlCenter.activePage, item = p.testPicker.testControl(key)
            if (!item || !item.enabled || !item.visible) return false
            const top = item.mapToItem(p.contentItem,0,0).y
            p.contentY = Math.max(0, Math.min(top - p.height / 2, p.contentHeight - p.height))
            return rootShell.dockTestEvent.mouseClick(item, item.width/2,item.height/2, Qt.LeftButton, Qt.NoModifier,5)
        }
        function icon(key: string): string {
            const tile=controlCenter.activePage.testPicker.testControl("entry:"+key)
            function read(item) {
                if (!item) return null
                if (typeof item.testIcon === "function") return item.testIcon()
                for (const child of item.children ?? []) {
                    const value=read(child)
                    if (value) return value
                }
                return null
            }
            return JSON.stringify(read(tile))
        }
        function edit(value: string): void { controlCenter.activePage.testPicker.testControl("search").text=value }
        function find(): bool { return rootShell.dockTestEvent.keyClick(Qt.Key_F, Qt.ControlModifier, 5) }
        function key(key: int): bool { return rootShell.dockTestEvent.keyClick(key, Qt.NoModifier, 5) }
        function style(s: string): void { Theme.setUiStyle(s) }
        function language(s: string): void { I18n.select(s) }
        function scale(n: real): void { FontConfig.setScale(n) }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class DockAppPickerTests(unittest.TestCase):
    def test_select_search_reorder_persist(self):
        session = display.BarEdgesTests()
        session.setUp()
        self.addCleanup(session.doCleanups)
        shell = Path(session.shell)
        display.inject(shell, "    id: rootShell\n", SHELL)
        display.inject(shell.parent / "controlcenter/CCDockPage.qml", "    id: dockPage\n",
                       "    property alias testPicker: apps\n")
        display.inject(shell.parent / "controlcenter/DockAppPicker.qml", "    id: picker\n", PICKER)
        display.inject(shell.parent / "controlcenter/DockAppPicker.qml", "    component AppIcon: Item {\n",
                       "        function testIcon() { return [String(image.source), image.visible, initial.visible, initial.text] }\n")
        apps = Path(session.env["XDG_DATA_HOME"]) / "applications"
        apps.mkdir(parents=True)
        samples = [("x-aurora", "Blue Editor"), ("x-tides", "Blue Music"), ("x-console", "Терминал")]
        samples.extend((f"x-demo-{n:03}", f"Demo {n:03}") for n in range(56))
        svg = apps / "fixture.svg"
        svg.write_text('<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><circle cx="16" cy="16" r="13" fill="#227799"/></svg>')
        theme = apps.parent / "icons/hicolor"
        (theme / "scalable/apps").mkdir(parents=True)
        (theme / "index.theme").write_text("[Icon Theme]\nName=Hicolor\nDirectories=scalable/apps\n"
                                         "[scalable/apps]\nSize=32\nType=Scalable\nMinSize=8\nMaxSize=512\nContext=Applications\n")
        (theme / "scalable/apps/fenestra-valid-dock-fixture.svg").write_bytes(svg.read_bytes())
        for key, name in samples:
            icon = {"x-aurora":str(svg), "x-tides":"fenestra-test-nonexistent-icon-cc",
                    "x-demo-000":"fenestra-valid-dock-fixture"}.get(key, "")
            (apps / (key + ".desktop")).write_text(
                f"[Desktop Entry]\nType=Application\nName={name}\nExec=/bin/true\nIcon={icon}\n")
        # No machine-specific applications affect this fixture.
        session.env["XDG_DATA_DIRS"] = session.env["XDG_DATA_HOME"]
        config = shell.parent / "dock-config.json"
        existing = json.loads(config.read_text())
        recorded = ["x-console.desktop", "x-missing.desktop", "x-aurora.desktop"]
        config.write_text(json.dumps({**existing, "pinnedApps": recorded}))
        def call(*args):
            return session.call(*args, target="testdockpicker")
        def wait(predicate, label):
            return display.until(lambda: json.loads(call("state")), lambda s: s and predicate(s), label)
        def click(action):
            self.assertEqual(call("click", action), "true", action)
        with session.shell_session():
            call("init")
            state = wait(lambda s: len(s["pins"]) == 2 and s["rowSize"] and min(s["rowSize"]) >= 40, "pinned desktop entries")
            self.assertEqual(state["saved"], recorded)
            self.assertTrue(all(v >= 40 for v in state["rowSize"]), state)
            call("find")
            wait(lambda s: s["editing"], "Ctrl+F scrolls to the local app search")
            call("key","16777220")  # Empty Enter returns to the order tab, not a destructive action.
            wait(lambda s: not s["editing"], "empty search keyboard focus")
            call("key","16777220")
            self.assertEqual(json.loads(call("state"))["saved"], recorded)
            self.assertEqual(call("click","up:x-console.desktop"), "false")
            click("down:x-console.desktop")
            wait(lambda s: s["pins"][0].startswith("x-aurora"), "actual move-later button")
            self.assertIn("x-missing.desktop", json.loads(config.read_text())["pinnedApps"])
            click("catalog")
            state = wait(lambda s: not s["order"] and len(s["catalog"]) == len(samples) and s["fits"], "catalog")
            self.assertGreater(state["size"][0], 120)
            self.assertGreaterEqual(state["size"][1], 40)
            display.until(lambda: json.loads(call("icon","x-aurora.desktop")),
                          lambda a: a and a[0]==svg.as_uri() and a[1] and not a[2], "valid local SVG paints normally")
            display.until(lambda: json.loads(call("icon","x-tides.desktop")),
                          lambda a: a==["",False,True,"B"], "missing theme icon paints its initial, not a checkerboard")
            display.until(lambda: json.loads(call("icon","x-demo-000.desktop")),
                          lambda a: a and a[0] and a[1] and not a[2], "valid icon name found in local XDG theme")
            self.assertTrue(state["hasMore"])
            self.assertEqual(state["rendered"],48)
            click("more")
            wait(lambda s: s["rendered"]==len(samples) and not s["hasMore"], "fetch next catalog page")
            # A fresh search includes entries from beyond the initial 48.
            click("search")
            call("edit","x-demo-054")
            wait(lambda s: len(s["catalog"])==1 and s["catalog"][0].startswith("x-demo-054"), "unrendered desktop ID")
            call("edit","  BLUE    TiDes ")
            state = wait(lambda s: len(s["catalog"])==1 and s["editing"], "multiword name + ID search")
            self.assertFalse(state["firstActive"])
            call("key", "16777220")  # Return leaves the field, select first result.
            wait(lambda s: not s["editing"], "keyboard results focus")
            call("key", "16777220")
            wait(lambda s: s["firstActive"] and len(s["pins"]) == 3, "keyboard pin")
            click("entry:x-tides.desktop")
            wait(lambda s: not s["firstActive"] and len(s["pins"]) == 2, "same tile unpins")
            click("search")
            call("edit","missing.app")
            wait(lambda s: s["empty"] and not s["catalog"], "empty search result")
            click("clear")
            wait(lambda s: s["search"] == "" and s["editing"] and len(s["catalog"]) == len(samples), "clear search")
            for style, language, scale in product(("classic", "material", "glass"), ("ru","en"), (1.0,1.5)):
                call("style", style); call("language", language); call("scale", str(scale))
                state = wait(lambda s: (s["style"],s["language"],s["scale"])==(style,language,scale) and s["fits"],
                             f"responsive catalog: {style}, {language}, {scale}")
                self.assertIn("Найти" if language=="ru" else "Find", state["filterPlaceholder"])
                self.assertGreaterEqual(state["size"][1], 40)
            click("order")
            wait(lambda s: s["order"] and not s["editing"], "return to dock order")
            click("remove:x-aurora.desktop")
            wait(lambda s: len(s["pins"])==1, "remove saved pin")
            self.assertEqual(set(json.loads(config.read_text())["pinnedApps"]), {"x-console.desktop", "x-missing.desktop"})
        self.assertNotRegex(session.log.read_text(), r"(?:TypeError|ReferenceError|Binding loop|DockAppPicker.*(?:Error|not a type))")
        with session.shell_session():
            call("init")
            wait(lambda s: len(s["pins"]) == 1 and len(s["saved"]) == 2, "restart preserves resolved and missing pin")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
