"""The real player's layout and controls, on a private display with a synthetic MPRIS roster."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display


SOURCE = """
    property int qaCount: 0
    readonly property var qaRoster: [qaFirst, qaSecond].slice(0, qaCount)
    property var qaEvent: null
    component TestPlayer: QtObject {
        property bool isPlaying: true
        readonly property int playbackState: isPlaying ? MprisPlaybackState.Playing : MprisPlaybackState.Paused
        property string identity: "Studio"
        property string desktopEntry: identity
        property string trackTitle: "Field study <not markup>"
        property string trackArtist: "A performer"
        property string trackAlbum: "Session B"
        property string trackArtUrl: ""
        property real position: 0
        property bool positionSupported: true
        property bool lengthSupported: true
        property real reportedLength: 180
        // Quickshell 0.3.2 returns the current position when length is missing.
        readonly property real length: lengthSupported ? reportedLength : position
        property bool canControl: true
        property real volume: 0.73
        property bool volumeSupported: true
        property bool canSeek: true
        property bool canTogglePlaying: true
        property bool canGoNext: true
        property bool canGoPrevious: true
        property bool shuffleSupported: true
        property bool loopSupported: true
        property bool shuffle: false
        property int loopState: 0
        property int skips: 0
        function seek(delta) { position += delta }
        function next() { skips++ }
        function previous() { skips-- }
        function togglePlaying() { isPlaying = !isPlaying }
    }
    TestPlayer { id: qaFirst }
    TestPlayer { id: qaSecond; identity: "Radio"; isPlaying: false; trackTitle: "Second source" }
    IpcHandler {
        target: "playerdeckqa"
        function sources(count: int): void { root.qaCount = count; root.updatePlayer() }
        function noMetadata(): void {
            qaFirst.trackArtist = ""; qaFirst.trackAlbum = ""; qaFirst.reportedLength = 0
            qaFirst.position = 0; qaFirst.volumeSupported = false; qaFirst.canSeek = false
            root.updatePlayer()
        }
        function timeline(hasPosition: bool, hasLength: bool, at: real): void {
            qaFirst.positionSupported = hasPosition; qaFirst.lengthSupported = hasLength; qaFirst.position = at
        }
        function control(value: bool): void { qaFirst.canControl = value }
        function fit(style: string, scale: real, width: int): void {
            Theme.setUiStyle(style); FontConfig.setScale(scale); playerCard.preferredWidth = width
        }
        function input(): bool {
            // On a headless seat QtTest has no global focusWindow; give its
            // native key events the mapped QQuickItem's window as fallback.
            try { root.qaEvent = Qt.createQmlObject("import QtTest; TestEvent {}", playerCard) } catch (e) {}
            return !!root.qaEvent
        }
        function key(name: string): bool {
            const keys = { pause: Qt.Key_K, seek: Qt.Key_Right, next: Qt.Key_Right,
                           shuffle: Qt.Key_S, repeat: Qt.Key_L, louder: Qt.Key_Up }
            playerCard.forceActiveFocus()
            return root.qaEvent.keyClick(keys[name], name === "next" ? Qt.ShiftModifier : Qt.NoModifier, 0)
        }
        function click(name: string): bool {
            const item = name === "source" ? chipsRow.itemAtIndex(1) :
                name === "mute" ? muteBtn : name === "help" ? shortcutsBtn : playBtn
            if (!item || !item.visible || !item.enabled) return false
            const pt = item.mapToItem(root.contentItem, item.width/2, item.height/2)
            return root.qaEvent.mouseClick(root.contentItem, pt.x, pt.y, Qt.LeftButton, Qt.NoModifier, 0)
        }
        function state(): string {
            const controls = [titleText, seekBar, playBtn, shuffleBtn, prevBtn, nextBtn, loopBtn, muteBtn, shortcutsBtn]
            const bounds = controls.filter(item => item.visible).map(item => {
                const pt = item.mapToItem(mediaViewport.contentItem, 0, 0)
                return [Math.round(pt.x), Math.round(pt.x + item.width)]
            })
            return JSON.stringify({ width:mediaViewport.width, bounds, style:Theme.uiStyle, scale:FontConfig.scale,
                title:titleText.text, artist:artistLabel.visible, album:albumLabel.visible, status:statusText.text,
                plain:titleText.textFormat === Text.PlainText, duration:durationText.text, seek:seekBar.visible,
                elapsed:elapsedText.visible ? elapsedText.text : "", canSeek:root.canSeekNow, percent:percentText.text,
                writable:[muteBtn,volumeSlider,shuffleBtn,loopBtn,prevBtn,playBtn,nextBtn].map(x => x.enabled),
                volume:volumeGroup.visible, level:qaFirst.volume, position:qaFirst.position, skips:qaFirst.skips,
                shuffle:qaFirst.shuffle, repeat:qaFirst.loopState, help:root.shortcutsOpen, active:root.playerName,
                sources:chipsRow.visible, empty:emptyState.visible, open:root.visible, art:coverArt.status})
        }
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class PlayerDeckTests(unittest.TestCase):
    def setUp(self):
        self.f = display.BarEdgesTests("runTest")
        self.addCleanup(self.f.doCleanups)
        self.f.setUp()
        cfg = Path(self.f.shell).parent
        (cfg / "language.json").write_text('{"language":"en"}')
        player = cfg / "PlayerPopup.qml"
        source = player.read_text()
        original = "var players = Mpris.players ? Mpris.players.values : []"
        self.assertEqual(source.count(original), 1)
        player.write_text(source.replace(original, "var players = root.qaRoster"))
        # All three consumers observe the same private bus in production. A bar
        # reading an empty fixture roster would correctly discard the new pin.
        for filename, popup in (("MprisModule.qml", "root.popup"), ("ControlCenter.qml", "root.playerPopup")):
            path = cfg / filename
            source = path.read_text()
            self.assertIn(original, source)
            path.write_text(source.replace(original, f"var players = {popup}?.qaRoster ?? []"))
        display.inject(player, "    id: root\n", SOURCE)

    def call(self, *args):
        return self.f.call(*args, target="playerdeckqa")

    def state(self):
        return json.loads(self.call("state"))

    def open(self, count):
        self.f.call("toggle", target="playerpopup")  # public shell IPC, not direct QML visibility
        self.call("sources", str(count))
        display.until(self.state, lambda s: s["open"] and s["active"] == "Studio", "player opened")

    def test_metadata_capabilities_and_scaled_layout(self):
        with self.f.shell_session():
            self.open(1)
            for style in ("material", "glass", "classic"):
                for scale, width in ((1.0, 454), (1.5, 212)):
                    with self.subTest(style=style, scale=scale):
                        self.call("fit", style, str(scale), str(width))
                        s = display.until(self.state, lambda x: x["style"] == style and x["scale"] == scale
                            and (x["width"] < 280 if scale > 1 else x["width"] > 350)
                            and all(-1 <= lo < hi <= x["width"]+1 for lo, hi in x["bounds"]), "deck fits")
                        self.assertTrue(s["plain"] and s["artist"] and s["album"] and s["volume"] and s["seek"])
                        self.assertEqual((s["title"], s["duration"]), ("Field study <not markup>", "3:00"))
            self.call("noMetadata")
            s = display.until(self.state, lambda x: not x["seek"] and not x["volume"], "missing capabilities")
            self.assertFalse(s["album"] or s["artist"])
            self.assertEqual(s["duration"], "Duration unknown")
            self.call("sources", "0")
            display.until(self.state, lambda x: x["empty"], "disconnected card")

    def test_stream_length_and_position_are_independently_optional(self):
        with self.f.shell_session():
            self.open(1)
            for present, known, pos, text, duration, bar in (
                    (True, False, 80, "1:20", "Duration unknown", False),
                    (True, False, 83, "1:23", "Duration unknown", False),
                    (False, True, 0, "", "Duration · 3:00", False),
                    (False, False, 0, "", "Duration unknown", False),
                    (True, True, 0, "0:00", "3:00", True)):
                with self.subTest(position=present, length=known, value=pos):
                    self.call("timeline", str(present).lower(), str(known).lower(), str(pos))
                    s = display.until(self.state, lambda x: (x["elapsed"], x["duration"]) == (text, duration), "timeline")
                    self.assertEqual((s["seek"], s["canSeek"]), (bar, bar))

    def test_read_only_player_shows_state_but_accepts_no_writes(self):
        with self.f.shell_session():
            self.open(1)
            if self.call("input") != "true":
                self.skipTest("QtTest input unavailable")
            self.call("control", "false")  # property support stays true
            s = display.until(self.state, lambda x: x["writable"] == [False]*7, "read-only deck")
            self.assertTrue(s["volume"] and s["seek"])  # readable progress, not an interactive slider
            self.assertEqual((s["percent"], s["canSeek"]), ("73%", False))
            for key in ("pause", "seek", "next", "shuffle", "repeat", "louder"):
                self.assertEqual(self.call("key", key), "true", key)
            self.assertEqual(self.call("click", "mute"), "false")
            after = self.state()
            for field in ("status", "position", "skips", "shuffle", "repeat", "level", "percent"):
                self.assertEqual(after[field], s[field], field)
            self.call("control", "true")
            display.until(self.state, lambda x: all(x["writable"]) and x["canSeek"], "controls restored")

    def test_pointer_shortcuts_and_source_picker(self):
        with self.f.shell_session():
            self.open(2)
            if self.call("input") != "true":
                self.skipTest("QtTest input unavailable")
            self.assertTrue(self.state()["sources"])
            for name in ("pause", "seek", "next", "shuffle", "repeat", "louder"):
                self.assertEqual(self.call("key", name), "true", name)
            s = self.state()
            self.assertEqual((s["status"], s["position"], s["skips"], s["shuffle"], s["repeat"]),
                             ("Paused", 5, 1, True, 1))
            self.assertAlmostEqual(s["level"], .78)
            for name, key, expected in (("mute", "level", 0), ("mute", "level", .78),
                ("play", "status", "Now playing"), ("help", "help", True), ("source", "active", "Radio")):
                self.assertEqual(self.call("click", name), "true", name)
                display.until(self.state, lambda s: s[key] == expected, name)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
