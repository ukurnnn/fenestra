"""Packaged defaults and Control Center exports must work from a legal Linux path."""
import json
import os
from pathlib import Path
import shutil
import unittest

import test_bar_edges_ipc as display


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class CheckoutPaths(unittest.TestCase):
    def test_reserved_url_characters_in_shell_path(self):
        fixture = display.BarEdgesTests()
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()  # rejects a real login's bus or Wayland display
        fixture.use_fixture_stream()
        config = Path(fixture.shell).parent
        home = Path(fixture.env["HOME"])
        checkout = shutil.copytree(config, home / "Fenestra 50% #1")
        fixture.shell = str(checkout / "shell.qml")
        downloads = home / "Downloads"
        downloads.mkdir()
        fixture.env["XDG_DOWNLOAD_DIR"] = str(downloads)
        custom = checkout / "widget-config.default.json"
        custom.write_text(json.dumps({**json.loads(custom.read_text()), "gridSize": 24}))
        display.inject(Path(fixture.shell), "    id: rootShell\n", """
    IpcHandler {
        target: "checkoutpathsqa"
        function exportFromGeneral(): bool {
            // Select the real keyboard-accessible Export tile by action ID,
            // not by the visual ordering of General page sections.
            const navigation = controlCenter.activePage?.gridNavigation
            if (!navigation) return false
            for (let i = 0; i < navigation.count; ++i) {
                const tile = navigation.itemAt(i)
                if (tile?.objectName === "cc-general-settings-export" && tile.enabled) {
                    tile.activate()
                    return true
                }
            }
            return false
        }
        function status(): string {
            return JSON.stringify([controlCenter.settingsBusy, controlCenter.settingsStatus, controlCenter.lastBackupPath])
        }
    }
""")
        with fixture.shell_session():
            fixture.call("open", "general", target="controlcenter")
            display.until(lambda: fixture.call("pageReady", "general"), lambda s: s == "true", "General page")
            self.assertEqual(fixture.call("exportFromGeneral", target="checkoutpathsqa"), "true")
            _, message, filename = display.until(
                lambda: json.loads(fixture.call("status", target="checkoutpathsqa")),
                lambda s: not s[0] and s[1], "completed settings export")
            self.assertTrue(filename, message)
            result = Path(filename)
            self.assertEqual(result.parent, downloads)
            files = json.loads(result.read_text())["files"]
            self.assertEqual(files["widget-config.json"]["gridSize"], 24)
            self.assertEqual(json.loads((config / "widget-config.json").read_text())["gridSize"], 24)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
