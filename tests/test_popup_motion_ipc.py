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
    property var qaMotionFrames: []
    property string qaMotionAction: ""
    property var qaMotionObservation: []
    function qaReadFrame() {
        return [reveal.progress, reveal.spatialProgress, opened, visible,
                contentItem.enabled, WlrLayershell.keyboardFocus === WlrKeyboardFocus.None]
    }
    function qaInterruptClose() {
        if (opened || !visible || reveal.progress <= 0 || reveal.progress >= 1 || !qaMotionAction) return
        const action = qaMotionAction, before = qaReadFrame()
        qaMotionAction = ""
        if (action === "reverse") opened = true
        else Theme.motionProfile = "reduced"
        qaMotionObservation = [before, qaReadFrame()]
    }
    Connections {
        target: reveal
        function onProgressChanged() {
            if (launcher.qaMotionAction) Qt.callLater(launcher.qaInterruptClose)
            launcher.qaMotionFrames.push(launcher.qaReadFrame())
        }
        function onSpatialProgressChanged() {
            launcher.qaMotionFrames.push(launcher.qaReadFrame())
        }
    }
    IpcHandler {
        target: "launchermotionqa"
        function prepare(style: string): void {
            Theme.uiStyle = style; Theme.sheenEnabled = true; launcher.qaMinHeight = 10000
        }
        function profile(name: string, speed: real): void {
            // Exercise the runtime motion bindings without generating multiple
            // asynchronous config writes. Persistence/Settings setters have
            // their own IPC tests; this fixture only prepares a render state.
            Theme.uiStyle = "material"
            Theme.sheenEnabled = true
            Theme.motionProfile = name
            Theme.motionSpeed = speed
            launcher.qaMotionFrames = []
            launcher.qaMotionObservation = []
        }
        function interrupt(action: string): void {
            launcher.qaMotionAction = action
            launcher.qaMotionObservation = []
        }
        function profileSample(): string {
            return JSON.stringify({frame:launcher.qaReadFrame(), frames:launcher.qaMotionFrames,
                observation:launcher.qaMotionObservation, enter:reveal.enterDuration, exit:reveal.exitDuration,
                running:reveal.running || reveal.spatialMotion.running,
                theme:[Theme.materialMotion, Theme.motionProfile, Theme.motionSpeed, Theme.motionOvershoot],
                spring: reveal.spatialMotion.easing.type === Easing.OutBack})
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

            def profile_state():
                return json.loads(shell.call('profileSample', target='launchermotionqa'))

            shell.call('profile', 'expressive', '0.5', target='launchermotionqa')
            expressive = [True, 'expressive', 0.5, 1.1]
            prepared = display.until(profile_state,
                                     lambda s: s['theme'] == expressive and not s['running'],
                                     'expressive Material profile prepared')
            slow = prepared['enter']
            self.assertGreater(slow, 300)
            shell.call('toggle', target='launcher')
            settled = display.until(profile_state,
                                    lambda s: s['frame'][:4] == [1, 1, True, True] and not s['running'],
                                    'expressive launcher settled')
            self.assertEqual(settled['theme'], expressive)
            self.assertTrue(settled['spring'], 'Material opening uses OutBack')
            frames = settled['frames']
            self.assertTrue(all(0 <= f[0] <= 1 for f in frames), 'opacity must remain bounded')
            self.assertTrue(any(f[1] > 1 for f in frames),
                            f'spatial spring overshoots; peak={max((f[1] for f in frames), default=None)}; '
                            f'frame count={len(frames)}; theme={settled["theme"]}')
            self.assertTrue(all(f[1] <= 1.2 for f in frames), 'bounded spatial overshoot')

            # Logical close immediately drops the full-screen input and keyboard
            # while native frames finish. Retarget from an observed partial frame.
            shell.call('interrupt', 'reverse', target='launchermotionqa')
            shell.call('toggle', target='launcher')
            observed = display.until(profile_state, lambda s: bool(s['observation']), 'launcher reversing')['observation']
            before, after = observed
            self.assertTrue(0 < before[0] < 1 and before[2:] == [False, True, False, True])
            self.assertAlmostEqual(before[0], after[0], places=5)
            self.assertAlmostEqual(before[1], after[1], places=5)
            self.assertTrue(after[2] and after[3])
            display.until(profile_state, lambda s: s['frame'][0:2] == [1, 1], 'launcher reverse settled')

            shell.call('profile', 'calm', '2', target='launchermotionqa')
            fast = profile_state()['enter']
            self.assertLess(fast, slow)
            # Use a slow exit so a loaded CI runner necessarily has
            # an observable intermediate frame before reduction.
            shell.call('profile', 'expressive', '0.5', target='launchermotionqa')
            shell.call('interrupt', 'reduce', target='launchermotionqa')
            shell.call('toggle', target='launcher')
            observed = display.until(profile_state, lambda s: bool(s['observation']), 'launcher reduced mid-close')['observation']
            self.assertEqual(observed[1][0:2], [0, 0])
            self.assertFalse(observed[1][2])
            display.until(profile_state, lambda s: not s['frame'][3], 'reduced closes immediately')
            shell.call('toggle', target='launcher')
            self.assertEqual(profile_state()['frame'][0:2], [1, 1])
            shell.call('toggle', target='launcher')
            self.assertFalse(profile_state()['frame'][3])


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
