"""Feed the bar a private MPRIS roster; no real media player or session bus data."""
import json
import os
from pathlib import Path
import time
import unittest

import test_bar_edges_ipc as display


SOURCE = """
    QtObject { id: qaRoster; property var values: [] }
    QtObject {
        id: qaPaused
        property int playbackState: MprisPlaybackState.Paused
        property bool isPlaying: false
        property string dbusName: "org.mpris.MediaPlayer2.fixture"
        property string desktopEntry: "fixture"
        property string identity: "Fixture"
        property string trackTitle: "First track"
        property string trackArtist: ""
        property string trackAlbum: ""
        property string trackArtUrl: ""
        property real position: 100
        property real length: 300
    }
    IpcHandler {
        target: "mediafreshqa"
        function state(): string {
            return JSON.stringify([root.trackText, root.pendingStale, root.player !== null])
        }
        function add(): void { qaRoster.values = [qaPaused] }
        function remove(): void { qaRoster.values = [] }
        function title(value: string): void { qaPaused.trackTitle = value }
        function periodic(): int {
            return Array.from(root.data).filter(obj => obj instanceof Timer && obj.repeat && obj.running).length
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class MprisFreshnessTests(unittest.TestCase):
    def test_paused_player_and_transient_metadata_loss(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        view = Path(shell.shell).parent / "MprisModule.qml"
        # Replace only the MPRIS event source in a private copy. Production
        # signal subscriptions, selection, bar state and grace timers stay live.
        source = view.read_text().replace("Mpris.players ? Mpris.players.values : []", "qaRoster.values")
        source = source.replace("target: Mpris.players", "target: qaRoster").replace(
            "model: Mpris.players", "model: qaRoster.values")
        view.write_text(source)
        display.inject(view, "    id: root\n", SOURCE)
        def call(*args): return shell.call(*args, target="mediafreshqa")
        def state(): return json.loads(call("state"))

        with shell.shell_session():
            call("add")
            display.until(state, lambda s: s == ["First track", False, True], "paused media shown")
            with self.subTest("paused player has no recurring work"):
                self.assertEqual(call("periodic"), "0")
            call("title", "")
            with self.subTest("previous track persists through a brief metadata gap"):
                self.assertEqual(state(), ["First track", True, True])
                time.sleep(.45)
                self.assertEqual(state(), ["First track", True, True])
            call("title", "Next track")
            display.until(state, lambda s: s == ["Next track", False, True], "metadata restored")
            time.sleep(1.0)
            start = time.monotonic()
            call("remove")
            with self.subTest("fresh grace after recovery"):
                self.assertEqual(state()[:2], ["Next track", True])
                # The invalidation that preceded recovery must not clear the new track.
                time.sleep(1.65)
                self.assertEqual(state()[:2], ["Next track", True])
            display.until(state, lambda s: s == ["", False, False], "stale track expires", timeout=3.0)
            self.assertLess(time.monotonic() - start, 3.8, "one-shot grace was repeatedly restarted")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
