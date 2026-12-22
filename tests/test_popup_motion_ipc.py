"""Check real popup geometry and transitions without registering any production IPC."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display


LAUNCHER = '''
    property real qaMinHeight: 10000
    function qaSampleHeight() {
        if (launcher.visible && launcherBox.parent.height >= 340)
            qaMinHeight = Math.min(qaMinHeight, launcherBox.height)
    }
    Connections { target: launcherBox; function onHeightChanged() { launcher.qaSampleHeight() } }
    Connections { target: launcher; function onVisibleChanged() { launcher.qaSampleHeight() } }
    IpcHandler {
        target: "launchermotionqa"
        function prepare(style: string): void {
            Theme.uiStyle = style; Theme.sheenEnabled = true; launcher.qaMinHeight = 10000
        }
        function sample(): string {
            const surface = launcherBox.children.find(child => child instanceof GlassSurface)
            launcher.qaSampleHeight()
            return JSON.stringify([launcher.qaMinHeight, launcherBox.height, surface.opacity, surface.scale])
        }
    }
'''

OSD = '''
    property string qaAction: ""
    property var qaObservation: []
    function qaReact() {
        // Observe an actual intermediate frame, not the value of a timer.
        if (showing || !visible || pill.opacity <= 0 || pill.opacity >= 1 || !qaAction) return
        const action = qaAction, before = pill.opacity
        qaAction = ""
        if (action === "reverse") showOsd({icon:"",label:"Second level",value:62})
        else Theme.sheenEnabled = false
        qaObservation = [before, pill.opacity, showing, visible]
    }
    Connections {
        target: pill
        function onOpacityChanged() { if (root.qaAction) Qt.callLater(root.qaReact) }
    }
    IpcHandler {
        target: "osdmotionqa"
        function switchLayout(): string {
            // Same compositor event and Connections handler that drive the real OSD.
            // On Sway the disposable Niri stream must introduce its session first.
            // A disconnected or startup snapshot alone must never open the OSD.
            if (!NiriService.streamConnected) {
                NiriService.handleNiriEvent({WorkspacesChanged:{workspaces:[]}})
                NiriService.handleNiriEvent({KeyboardLayoutsChanged:{
                    keyboard_layouts:{current_idx:0,names:["English","Russian"]}}})
            }
            NiriService.handleNiriEvent({KeyboardLayoutSwitched:{idx:NiriService.keyboardLayoutIdx === 1 ? 0 : 1}})
            return JSON.stringify([root.showing, root.visible, pill.opacity])
        }
        function prepare(action: string): void { root.qaAction = action; root.qaObservation = [] }
        function sample(): string { return JSON.stringify([root.showing, root.visible, pill.opacity, root.qaObservation]) }
    }
'''


@unittest.skipUnless(os.getenv('FENESTRA_TEST_IPC') == '1', 'requires isolated Wayland and qs')
class PopupMotionTests(unittest.TestCase):
    def test_single_owner_and_reopen(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        shell.use_fixture_stream()
        display.inject(Path(shell.shell), "    id: rootShell\n", """
    IpcHandler {
        target: "popupowners"
        function state(): string {
            return JSON.stringify([calendarPopup, weatherPopup, clipboardMenu, themeMenu,
                powerMenu, audioPopup, networkPopup, playerPopup, appLauncher, controlCenter,
                sysPopup].map(w => w.visible))
        }
        function reopen(): void {
            calendarPopup.dismiss()
            calendarPopup.togglePanel()
        }
        function reopenClipboard(): bool {
            clipboardMenu.pending = "wipe"
            clipboardMenu.dismiss()
            clipboardMenu.togglePanel()
            return clipboardMenu.visible && clipboardMenu.pending === ""
        }
        function playerOpacity(): real { return playerPopup.contentItem.children.find(c => c instanceof GlassSurface).opacity }
        function monitor(): void { sysPopup.visible = true }
    }
""")

        def owners():
            return [i for i, v in enumerate(json.loads(shell.call("state", target="popupowners"))) if v]

        with shell.shell_session():
            for i, target in enumerate(("calendar", "weather", "clipboard", "thememenu", "powermenu",
                                        "audiopopup", "networkpopup", "playerpopup", "launcher", "controlcenter")):
                shell.call("toggle", target=target)
                display.until(owners, lambda v: v == [i], target)
                if target == "clipboard":
                    self.assertEqual(shell.call("reopenClipboard", target="popupowners"), "true")
                if target == "playerpopup":
                    display.until(lambda: shell.call("playerOpacity", target="popupowners"),
                                  lambda v: float(v) == 1, "player fully visible without playback")
            shell.call("monitor", target="popupowners")
            display.until(owners, lambda v: v == [10], "monitor")
            shell.call("toggle", target="calendar")
            display.until(owners, lambda v: v == [0], "calendar")
            shell.call("reopen", target="popupowners")
            self.assertEqual(owners(), [0])
            shell.call("toggle", target="calendar")
            display.until(owners, lambda v: not v, "closed")
        self.assertNotRegex(shell.log.read_text(), r"TypeError|ReferenceError|Binding loop|Cannot assign")

    def test_popup_layout_and_interruption(self):
        shell = display.BarEdgesTests('runTest')
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        shell.use_fixture_stream()
        base = Path(shell.shell).parent
        display.inject(base / 'AppLauncher.qml', '    id: launcher\n', LAUNCHER)
        osd = base / 'Osd.qml'
        osd.write_text(osd.read_text().replace('import QtQuick\n', 'import QtQuick\nimport Quickshell.Io\n', 1))
        display.inject(osd, '    id: root\n', OSD)

        def launcher():
            return json.loads(shell.call('sample', target='launchermotionqa'))

        def feedback():
            return json.loads(shell.call('sample', target='osdmotionqa'))

        with shell.shell_session():
            for style in ('classic', 'glass', 'material'):
                with self.subTest(style=style):
                    shell.call('prepare', style, target='launchermotionqa')
                    shell.call('toggle', target='launcher')  # exact shortcut target
                    try:
                        frame = display.until(launcher, lambda s: s[2] == 1, 'launcher settled')
                        self.assertEqual(frame[:2], [320, 320], 'search form changed height while appearing')
                        self.assertEqual(frame[3], 1)
                    finally:
                        shell.call('toggle', target='launcher')
                    self.assertEqual(shell.call('isOpen', target='launcher'), 'false')
            for action in ('reverse', 'reduce'):
                with self.subTest(exit=action):
                    shell.call('prepare', action, target='osdmotionqa')
                    self.assertTrue(json.loads(shell.call('switchLayout', target='osdmotionqa'))[0])
                    frame = display.until(feedback, lambda s: bool(s[3]), 'mapped OSD exit')
                    before, after, showing, visible = frame[3]
                    self.assertTrue(0 < before < 1)
                    if action == 'reverse':
                        self.assertAlmostEqual(after, before, places=5, msg='animation restarted at an endpoint')
                        self.assertTrue(showing and visible)
                        display.until(feedback, lambda s: s[:3] == [True, True, 1], 'new event settled')
                    else:
                        self.assertEqual([after, showing, visible], [0, False, False])
            # After reduction both a feedback event and a modal opening snap.
            self.assertEqual(json.loads(shell.call('switchLayout', target='osdmotionqa')), [True, True, 1])
            shell.call('toggle', target='launcher')
            self.assertEqual(launcher()[1:], [320, 1, 1])
            shell.call('toggle', target='launcher')
