"""Popups on a disposable Wayland session. No real device, radio or weather service is changed."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as bar


STATE = r"""
    IpcHandler {
        target: "popupcontentqa"
        function configure(edge: string, scale: real): void {
            Theme.sheenEnabled = false
            FontConfig.setScale(scale)
            BarConfig.setPosition(edge)
        }
        function weather(): string {
            return JSON.stringify([weatherModule.lastUpdated, weatherModule.weatherText,
                weatherModule.condition, weatherModule.lastRequestFailed, weatherModule.loading])
        }
        function refreshWeather(): void { weatherModule.refresh() }
        function network(): string {
            return JSON.stringify([networkPopup.connType, networkPopup.device, networkPopup.ssid,
                networkPopup.signal, networkPopup.ipAddr, networkPopup.wifiNetworks])
        }
        function speed(): string {
            networkPopup.sampleTraffic("test-sampler", 400, 900, 2000)
            networkPopup.sampleTraffic("test-sampler", 1900, 3900, 3500)
            const real = [networkPopup.rxSpeed, networkPopup.txSpeed]
            networkPopup.sampleTraffic("new-device", 9000, 9700, 4000)
            return JSON.stringify([...real, networkPopup.rxSpeed, networkPopup.txSpeed])
        }
    }
"""

PLAYER = r"""
    property bool qaListed: false
    QtObject {
        id: qaTrack
        property int playbackState: MprisPlaybackState.Playing
        property bool isPlaying: true
        property string identity: "Fixture player"
        property string desktopEntry: "qa-mpris"
        property string trackTitle: "A track with a long title <i>in plain text</i>"
        property string trackArtist: "A long artist name to test narrow layouts"
        property string trackAlbum: "Field Notes"
        property string trackArtUrl: ""
        property real position: 120
        property real length: 240
        property real volume: 1
        property bool shuffle: false
        property int loopState: 0
        property bool canSeek: true
        property bool canTogglePlaying: true
        function seek(delta) { position += delta }
        function togglePlaying() { isPlaying = !isPlaying }
    }
    IpcHandler {
        target: "contentplayerqa"
        function source(present: bool): void { root.qaListed = present; root.updatePlayer() }
        function narrow(): void {
            FontConfig.setScale(1.5)
            playerCard.preferredWidth = 212
        }
        function fits(): string {
            // Vertically overflow may scroll, but no horizontal controls may
            // disappear off the right edge at e.g. a compact HiDPI output.
            const items = [seekBar, volumeGroup, playBtn, shuffleBtn, prevBtn, nextBtn, loopBtn]
            const widths = items.map(i => {
                const pt = i.mapToItem(mediaViewport.contentItem, 0, 0)
                return [Math.round(pt.x), Math.round(pt.x + i.width)]
            })
            return JSON.stringify([mediaViewport.width, widths])
        }
        function media(): string {
            return JSON.stringify([!!root.player, root.trackText, root.progress,
                playerCard.opacity, root.revealProgress, emptyState.visible,
                retryTimer1.running, retryTimer2.running])
        }
    }
"""

CALENDAR = """
    IpcHandler {
        target: "contentcalendarqa"
        function testInput(): bool {
            try { root.qaInput = Qt.createQmlObject("import QtTest; TestEvent {}", calendarBox) } catch (e) {}
            return !!root.qaInput
        }
        function month(): int { return root.viewDate.getMonth() }
        function input(action: string): bool {
            if (action === "click")
                return root.qaInput.mouseClick(nextArea, nextArea.width/2, nextArea.height/2, Qt.LeftButton, Qt.NoModifier, 0)
            if (action === "keyboard") {
                prevArea.forceActiveFocus(Qt.TabFocusReason)
                return root.qaInput.keyClick(Qt.Key_Return, Qt.NoModifier, 0)
            }
            return false
        }
    }
    property var qaInput: null
"""


def stub(env, cmd, program):
    path = Path(env["HOME"]) / "bin" / cmd
    path.unlink(missing_ok=True)
    path.write_text("#!/bin/sh\n" + program)
    path.chmod(0o755)


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class PopupContentTests(unittest.TestCase):
    def setUp(self):
        shell = self.f = bar.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        # On Sway a dummy compositor adapter avoids polling a real login.
        # When a private native Hyprland is supplied, use its actual backend.
        if not shell.env.get("HYPRLAND_INSTANCE_SIGNATURE"):
            shell.use_fixture_stream()
        files = Path(shell.shell).parent
        bar.inject(files / "shell.qml", "    id: rootShell\n", STATE)
        bar.inject(files / "CalendarPopup.qml", "    id: root\n", CALENDAR)
        player = files / "PlayerPopup.qml"
        bar.inject(player, "    id: root\n", PLAYER)
        original = "var players = Mpris.players ? Mpris.players.values : []"
        source = player.read_text()
        self.assertIn(original, source)
        player.write_text(source.replace(original, "var players = qaListed ? [qaTrack] : []"))
        self.home = Path(shell.env["HOME"])
        stub(shell.env, "curl", 'cat "$HOME/qa-weather"')
        stub(shell.env, "nm-connection-editor", "exit 1")
        stub(shell.env, "ip", 'printf "%s\\n" "1: eth0 inet 192.0.2.1/24" "2: wlan0 inet 198.51.100.27/24"')
        stub(shell.env, "nmcli", r"""
case "$*" in
  *TYPE,STATE,DEVICE,CONNECTION*) printf '%s\n' 'wifi:connected:wlan0:Studio\: East' ;;
  *IN-USE,SIGNAL*) printf '%s\n' '*:84' ;;
  *IN-USE,SSID,SIGNAL,SECURITY*) printf '%s\n' '*:Studio\: East:84:WPA2' ':Cafe\\Lab:75:WPA3' ;;
  *WIFI*) echo enabled ;;
  *) exit 0 ;;
esac
""")
        (self.home / "qa-weather").write_text("Service temporarily unavailable")

    def get(self, target, fn):
        return json.loads(self.f.call(fn, target=target))

    def test_forecast_failure_preserves_cache_and_network_names(self):
        f = self.f
        def weather(): return self.get("popupcontentqa", "weather")
        with f.shell_session():
            f.call("toggle", target="weather")
            initial = bar.until(weather, lambda v: v[3] and not v[4], "invalid service response")
            self.assertEqual(initial[:3], [0, "N/A", ""])
            (self.home / "qa-weather").write_text("Ясно|+7°C|+6°C|48%|↗5 km/h|Test")
            f.call("refreshWeather", target="popupcontentqa")
            fresh = bar.until(weather, lambda v: v[0] > 0 and not v[3], "valid six-field forecast")
            self.assertEqual(fresh[1:3], ["+7°C", "Ясно"])
            (self.home / "qa-weather").write_text("unavailable|not a temperature|a|b|c|d")
            f.call("refreshWeather", target="popupcontentqa")
            failed = bar.until(weather, lambda v: v[3] and not v[4], "cached forecast")
            self.assertEqual(failed[:3], fresh[:3])
            f.call("toggle", target="networkpopup")
            net = bar.until(lambda: self.get("popupcontentqa", "network"),
                            lambda n: n[0] == "wifi" and len(n[-1]) == 2, "NetworkManager result")
            self.assertEqual(net[:5], ["wifi", "wlan0", "Studio: East", 84, "198.51.100.27/24"])
            self.assertEqual([x["ssid"] for x in net[-1]], ["Studio: East", r"Cafe\Lab"])
            self.assertEqual(self.get("popupcontentqa", "speed"), [1000, 2000, 0, 0])

    def test_disappearing_player_clears_card_and_retries(self):
        f = self.f
        def state(): return self.get("contentplayerqa", "media")
        with f.shell_session():
            f.call("toggle", target="playerpopup")
            f.call("source", "true", target="contentplayerqa")
            playing = bar.until(state, lambda v: v[0] and v[3] == 1, "media presented")
            self.assertEqual(playing[2:6], [0.5, 1, 1, False])
            f.call("narrow", target="contentplayerqa")
            bar.until(lambda: self.get("contentplayerqa", "fits"),
                      lambda s: 0 < s[0] <= 260 and all(-1 <= lo < hi <= s[0]+1 for lo, hi in s[1]),
                      "all player controls visible horizontally")
            f.call("source", "false", target="contentplayerqa")
            stopped = bar.until(state, lambda v: not v[0] and not v[6] and not v[7], "detached media")
            self.assertEqual(stopped[1:6], ["", 0, 1, 1, True])
        self.assertNotRegex(f.log.read_text(), r"TypeError|ReferenceError|Binding loop|Cannot assign")

    def test_calendar_mouse_and_keyboard_at_larger_font(self):
        f = self.f
        target = "contentcalendarqa"
        with f.shell_session():
            f.call("configure", "right", "1.5", target="popupcontentqa")
            f.call("toggle", target="calendar")
            if f.call("testInput", target=target) == "false":
                self.skipTest("QtTest input events not installed")
            current = int(f.call("month", target=target))
            self.assertEqual(f.call("input", "click", target=target), "true")
            bar.until(lambda: int(f.call("month", target=target)), lambda m: m == (current + 1) % 12, "pointer")
            self.assertEqual(f.call("input", "keyboard", target=target), "true")
            bar.until(lambda: int(f.call("month", target=target)), lambda m: m == current, "Return on Previous")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
