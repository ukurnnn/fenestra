"""Public shell entry points still work on an unrecognised compositor."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display


HOOK = """
    IpcHandler {
        target: "portableuiqa"
        function snapshot(): string {
            return JSON.stringify({backend:CompositorService.compositorId, logout:powerMenu.actions[1].cmd,
                layout:CompositorService.streamConnected, bar:mainPanel.visible, refraction:Theme.controlCenterRefraction,
                spaces:overviewLoader.item?.spaces.length ?? -1, windows:appLauncher.sessionWindows.length})
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class PortableUiIpcTests(unittest.TestCase):
    def test_unknown_session_keeps_shell_but_disables_compositor_operations(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()  # refuses to start on an ordinary login's display or bus
        display.inject(Path(shell.shell), "    id: rootShell\n", HOOK)
        home = Path(shell.env["HOME"])
        for command in ("niri", "hyprctl"):
            trap = home / "bin" / command
            trap.write_text("#!/bin/sh\nprintf '%s\\n' \"$*\" >>\"$HOME/compositor-calls\"\nexit 1\n")
            trap.chmod(0o700)
        for key in ("NIRI_SOCKET", "HYPRLAND_INSTANCE_SIGNATURE"):
            shell.env.pop(key, None)
        shell.env.update(XDG_CURRENT_DESKTOP="sway", FENESTRA_NIRI_GLASS="1")

        with shell.shell_session():
            shell.call("open", "diagnostics", target="controlcenter")
            self.assertEqual(shell.call("current", target="controlcenter"), "diagnostics")
            shell.call("toggle", target="launcher")
            self.assertEqual(shell.call("isOpen", target="launcher"), "true")
            shell.call("toggle", target="workspaceoverview")
            self.assertEqual(shell.call("isOpen", target="workspaceoverview"), "true")
            state = json.loads(shell.call("snapshot", target="portableuiqa"))
            self.assertEqual(state, dict(backend="unknown", logout=[], layout=False, bar=True, refraction=False,
                                         spaces=0, windows=0))
        self.assertFalse((home / "compositor-calls").exists(), "non-native compositor command executed")
