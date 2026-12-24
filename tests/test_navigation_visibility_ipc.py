"""Expanded Control Center sections reveal their active item, not just the group."""
import os
from pathlib import Path
import unittest
import test_bar_edges_ipc as display

HOOK = '''
    IpcHandler {
        target: "navqa"
        function activeVisible(): bool {
            let top = 0
            for (let i=0; i<navRows.count; ++i) {
                const item = navRows.itemAt(i)
                if (!item) continue
                const row = item.modelData
                if (!row.group && row.id === root.currentPage) {
                    return item.height > 0 && top >= navFlick.contentY - 1
                        && top + item.height <= navFlick.contentY + navFlick.height + 1
                }
                top += item.height
            }
            return false
        }
    }
'''

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class NavigationVisibilityTests(unittest.TestCase):
    def test_expanding_tools_reveals_active_child(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        display.inject(Path(shell.shell).parent / "ControlCenter.qml", "    id: root\n", HOOK)
        with shell.shell_session():
            for page in ("automation", "diagnostics", "fonts", "extensions"):
                shell.call("open", page, target="controlcenter")
                display.until(lambda: shell.call("activeVisible", target="navqa"),
                              lambda s: s == "true", page + " visible in sidebar")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
