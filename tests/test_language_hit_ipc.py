"""Click the actual Control Center language tabs, including the drag-strip overlap."""
import itertools
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display

HOOK = '''
    property var qaPointer: null
    IpcHandler {
        target: "languageqa"
        function configure(style: string, scale: real): void {
            Theme.setUiStyle(style)
            FontConfig.setScale(scale)
            if (!root.qaPointer) {
                try { root.qaPointer = Qt.createQmlObject('import QtTest; TestEvent {}', root) } catch (e) {}
            }
        }
        function state(): string {
            return JSON.stringify({ready: !!root.qaPointer && root.visible && panel.scale === 1 && qaLanguageTabs.width > 0,
                pointer: !!root.qaPointer, style: Theme.renderStyle, scale: FontConfig.scale, language: I18n.language,
                offset: [root.panelOffsetX, root.panelOffsetY]})
        }
        function click(code: string, edge: bool, top: bool): bool {
            if (!root.qaPointer) return false
            const tabs = qaLanguageTabs
            const x = edge ? (code === 'ru' ? 1 : tabs.width - 2) : tabs.width * (code === 'ru' ? .25 : .75)
            const y = top ? 4 : tabs.height - 4
            const p = tabs.mapToItem(root.contentItem, x, y)
            return root.qaPointer.mouseClick(root.contentItem, p.x, p.y, Qt.LeftButton, Qt.NoModifier, 0)
        }
        function accessibleSelect(code: string): bool {
            for (const tab of qaLanguageTabs.children) {
                if (tab.Accessible.role === Accessible.PageTab && tab.Accessible.name === code.toUpperCase()) {
                    tab.Accessible.pressAction()
                    return true
                }
            }
            return false
        }
        function close(): bool {
            const p = closeArea.mapToItem(root.contentItem, closeArea.width/2, 4)
            return root.qaPointer.mouseClick(root.contentItem, p.x, p.y, Qt.LeftButton, Qt.NoModifier, 0)
        }
        function drag(): void {
            const p = panel.mapToItem(root.contentItem, panel.width/2, 6)
            root.qaPointer.mousePress(root.contentItem, p.x, p.y, Qt.LeftButton, Qt.NoModifier, 0)
            root.qaPointer.mouseMove(root.contentItem, p.x+30, p.y+12, 0, Qt.LeftButton, Qt.NoModifier)
            root.qaPointer.mouseRelease(root.contentItem, p.x+30, p.y+12, Qt.LeftButton, Qt.NoModifier, 0)
        }
    }
'''


@unittest.skipUnless(os.getenv('FENESTRA_TEST_IPC') == '1', 'requires isolated Wayland and qs')
class LanguageHitTests(unittest.TestCase):
    def test_language_tabs_respond_across_entire_segment_and_panel_still_drags(self):
        fixture = display.BarEdgesTests('runTest')
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        cfg = Path(fixture.shell).parent
        (cfg / 'language.json').write_text('{"language":"ru"}\n')
        center = cfg / 'ControlCenter.qml'
        display.inject(center, '    id: root\n', HOOK)
        display.inject(center, '                        CCSectionTabs {\n', '                            id: qaLanguageTabs\n')
        def call(*args):
            return fixture.call(*args, target='languageqa')
        def state():
            return json.loads(call('state'))
        with fixture.shell_session():
            fixture.call('open', 'colors', target='controlcenter')
            call('configure', 'material', '1')
            # Skip the entire pointer test on CI images without QtTest, not
            # individual matrix cases (which would continue into the drag test).
            if not state()['pointer']:
                self.skipTest('QtTest required for simulated real pointer input')
            for style, scale in itertools.product(('material', 'classic', 'glass'), (1, 1.5)):
                with self.subTest(style=style, scale=scale):
                    call('configure', style, str(scale))
                    display.until(state, lambda s: s['ready'] and s['style'] == style and s['scale'] == scale, 'stable header')
                    for edge, top in itertools.product((False, True), (True, False)):
                        before = state()
                        code = 'en' if before['language'] == 'ru' else 'ru'
                        self.assertEqual(call('click', code, str(edge).lower(), str(top).lower()), 'true')
                        display.until(state, lambda s: s['language'] == code, f'{style} {scale} {code} edge={edge} top={top}')
                        self.assertEqual(state()['offset'], before['offset'])
                        display.until(lambda: json.loads((cfg / 'language.json').read_text())['language'], lambda s: s == code, 'language saved')
            code = 'en' if state()['language'] == 'ru' else 'ru'
            self.assertEqual(call('accessibleSelect', code), 'true')
            display.until(state, lambda s: s['language'] == code, 'accessible language tab')
            before = state()['offset']
            call('drag')
            display.until(state, lambda s: s['offset'] != before, 'panel drag still works')
            self.assertEqual(call('close'), 'true')
            display.until(state, lambda s: not s['ready'], 'top of close button remains clickable')


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
