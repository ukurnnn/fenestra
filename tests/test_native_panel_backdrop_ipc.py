"""Verify native-backing layer geometry and lifetimes on private Wayland.

Sway can verify actual layer requests but has no Niri Liquid Glass renderer;
this test does not assert optics or falsely treat stock blur as refraction.
"""
import os
from pathlib import Path
import subprocess
import unittest

from qml_fixture import stage_fixture
import test_bar_edges_ipc as display


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class NativePanelBackdropTests(unittest.TestCase):
    def test_exact_passive_layer_tracks_transforms_and_unmaps(self):
        fixture = display.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()  # rejects an ordinary desktop runtime and session bus
        shell = Path(fixture.shell).parent
        display.inject(shell / "NativePanelBackdrop.qml", "    id: root\n", '''
    function qaSnapshot() {
        // Reading the lazy-loader item while inactive would instantiate it.
        const win = backingLoader.active ? backingLoader.item : null
        return {engaged:engaged, window:!!win && win.visible,
            ready:!!win && win.visible && win.width === bounds.width && win.height === bounds.height,
            rect:[bounds.x,bounds.y,bounds.width,bounds.height],
            namespace:win?.WlrLayershell.namespace ?? "",
            passive:!!win && win.WlrLayershell.layer === WlrLayer.Top
                && win.WlrLayershell.keyboardFocus === WlrKeyboardFocus.None
                && win.exclusionMode === host.exclusionMode && !win.mask.item,
            margins:win ? [win.margins.left,win.margins.top,win.margins.right,win.margins.bottom] : [],
            anchors:win ? [win.anchors.left,win.anchors.top,win.anchors.right,win.anchors.bottom] : []}
    }
''')
        entry = stage_fixture(shell, "native-panel-backdrop.qml")
        result = subprocess.run(["qs", "-p", str(entry)], env=dict(fixture.env, WAYLAND_DEBUG="client"),
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, timeout=25)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("NATIVE_PANEL_GEOMETRY_OK", result.stdout)
        self.assertRegex(result.stdout, r'get_layer_surface\([^\n]*"fenestra-liquid-glass-v2-r24"')
        self.assertNotRegex(result.stdout, r"(?:NATIVE_PANEL_FAIL|TypeError|ReferenceError|Binding loop|Failed to load configuration)")
