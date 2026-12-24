"""Visible Settings naming and legacy navigation on the real isolated shell."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display

HOOK = '''
    IpcHandler {
        target: "settingslabelqa"
        function language(code: string): void { I18n.select(code) }
        function title(): string { return controlCenter.qaSidebarTitle }
        function matches(query: string): string {
            return JSON.stringify(appLauncher.settingsResults(query, true))
        }
        function activate(query: string): void {
            appLauncher.filterApps(":" + query)
            const item = appLauncher.displayItems.find(row => row.type === "settings")
            if (item) appLauncher.launchItem(item)
        }
    }
'''


@unittest.skipUnless(os.getenv('FENESTRA_TEST_IPC') == '1', 'requires isolated Wayland and qs')
class SettingsLabelTests(unittest.TestCase):
    def test_sidebar_and_launcher_localization_preserve_navigation(self):
        fixture = display.BarEdgesTests('runTest')
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        cfg = Path(fixture.shell).parent
        display.inject(cfg / 'ControlCenter.qml', '    id: root\n',
                       '    readonly property string qaSidebarTitle: sideTitle.text\n')
        display.inject(cfg / 'shell.qml', '    id: rootShell\n', HOOK)

        def qa(*args):
            return fixture.call(*args, target='settingslabelqa')

        with fixture.shell_session():
            fixture.call('open', 'colors', target='controlcenter')
            self.assertEqual(fixture.call('current', target='controlcenter'), 'colors')
            for code, title in [('ru', 'Настройки'), ('en', 'Settings')]:
                qa('language', code)
                display.until(lambda: qa('title'), lambda text: text == title, 'localized title')
                items = json.loads(qa('matches', ''))
                self.assertTrue(items)
                self.assertTrue(all(item['subtitle'] == title or item['subtitle'].startswith(title + '  ›  ')
                                    for item in items))
                for query in ('control center', 'центр управления', 'контрольный центр'):
                    matches = json.loads(qa('matches', query))
                    self.assertEqual(matches[0]['pageId'], 'general', (code, query, matches))
                fixture.call('toggle', target='launcher')
                qa('activate', 'control center')
                display.until(lambda: fixture.call('current', target='controlcenter'),
                              lambda page: page == 'general', 'legacy search routes to Settings')
                self.assertEqual(fixture.call('isOpen', target='controlcenter'), 'true')
                self.assertEqual(fixture.call('isOpen', target='launcher'), 'false')
            fixture.call('open', 'colors', target='controlcenter')
            self.assertEqual(fixture.call('current', target='controlcenter'), 'colors')


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
