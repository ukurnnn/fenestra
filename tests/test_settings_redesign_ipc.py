"""Hit-test the live CC toolbar and preview controls inside a disposable Wayland session."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display

HOOK = """
    property var ccInput: null
    IpcHandler {
        target: "ccinput"
        function key(name: string): bool {
            if (!root.ccInput) root.ccInput = Qt.createQmlObject("import QtTest; TestEvent {}", root.contentItem)
            const key = {toolbar:Qt.Key_F6, left:Qt.Key_Left, right:Qt.Key_Right,
                         down:Qt.Key_Down, plus:Qt.Key_Plus, minus:Qt.Key_Minus, tab:Qt.Key_Tab, enter:Qt.Key_Return, escape:Qt.Key_Escape}[name]
            return root.ccInput.keyClick(key, Qt.NoModifier, 0)
        }
        function clickPreview(index: int, end: bool): bool {
            const tile = root.activePage.gridNavigation.itemAt(index)
            return root.ccInput.mouseClick(tile, end ? tile.width - 2 : 2, tile.height / 2,
                                           Qt.LeftButton, Qt.NoModifier, 0)
        }
        function wheel(): string {
            const row = root.activePage.gridNavigation.itemAt(1)
            const item = row.children[0].children.find(c => c instanceof CCSlider)
            const result = [DockConfig.effectiveIconSize]
            for (const delta of [30, 30, 60, -120]) {
                root.ccInput.mouseWheel(item, item.width/2, item.height/2, Qt.NoButton, Qt.NoModifier, 0, delta, 0)
                result.push(DockConfig.effectiveIconSize)
            }
            DockConfig.setIconSize(44)
            result.push(item.value)
            root.ccInput.mouseWheel(item, item.width/2, item.height/2, Qt.NoButton, Qt.NoModifier, 0, -120, 0)
            result.push(DockConfig.effectiveIconSize)
            return JSON.stringify(result)
        }
        function state(): string {
            return JSON.stringify({page:root.currentPage, visible:root.visible, zone:root.navZone,
                rows:navRows.count, loaders:pageRepeater.count, loaded:Object.keys(root.loadedPages),
                index:root.shortcutIndex, focus:keyHandler.activeFocus, lang:I18n.language,
                size:DockConfig.effectiveIconSize, style:Theme.renderStyle, ready:root.activeLoader?.reveal === 1 && !!root.activePage,
                buttons:Array.from({length:quickGrid.count}, (_,i)=>quickGrid.itemAt(i)?.keyboardFocused)})
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Quickshell")
class SettingsInputTests(unittest.TestCase):
    def test_toolbar_keyboard_and_preview_edges(self):
        session = display.BarEdgesTests("runTest")
        self.addCleanup(session.doCleanups)
        session.setUp()
        session.use_fixture_stream()
        display.inject(Path(session.shell).parent / "ControlCenter.qml", "    id: root\n", HOOK)

        def call(*args):
            return session.call(*args, target="ccinput")

        def wait(**values):
            return display.until(lambda: json.loads(call("state")),
                                 lambda s: all(s[k] == v for k, v in values.items()), str(values))

        def key(name):
            self.assertEqual(call("key", name), "true")

        with session.shell_session():
            wait(visible=False, rows=0, loaders=0, loaded=[])
            session.call("open", "colors", target="controlcenter")
            initial = wait(visible=True, page="colors", focus=True, ready=True, loaded=["colors"])
            self.assertGreater(initial["rows"], 0)
            self.assertGreater(initial["loaders"], 0)
            key("toolbar")
            s = wait(zone="toolbar", index=0)
            self.assertEqual(s["buttons"], [True, False, False, False, False])
            key("left")
            key("left")
            wait(index=5)
            key("enter")
            wait(lang="ru" if initial["lang"] == "en" else "en", page="colors")
            key("toolbar")
            wait(zone="sidebar")
            for i, style in ((1, "classic"), (0, "glass"), (2, "material")):
                self.assertEqual(call("clickPreview", str(i), str(i == 0).lower()), "true")
                wait(style=style, page="colors")
            key("toolbar")
            key("tab")
            wait(zone="sidebar", page="fonts")
            session.call("open", "dock", target="controlcenter")
            wait(page="dock", ready=True)
            sizes = json.loads(call("wheel"))
            base = sizes[0]
            self.assertEqual(sizes, [base, base, base, base + 2, base, 44, 42])
            key("enter")
            key("down")
            key("plus")
            wait(zone="content", size=44)
            key("minus")
            wait(size=42)
            key("escape")
            wait(visible=False)
            session.call("open", "colors", target="controlcenter")
            wait(visible=True, page="colors", focus=True, ready=True, zone="sidebar")
        self.assertNotRegex(session.log.read_text(), r"(CCAction|CCChoiceGrid|CCSlider|CCQuickToggle|ControlCenter).*?(TypeError|ReferenceError|Binding loop)")
