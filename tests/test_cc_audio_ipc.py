"""Exercise the actual Control Center loader; only replace PipeWire/MPRIS boundaries."""
import itertools
import json
import os
from pathlib import Path
import subprocess
import unittest

import test_bar_edges_ipc as display

QA = """
    property bool qaDevices: true
    property bool qaMedia: true
    property var qaEvent: null
    component QaNode: QtObject {
        property string description: ""
        property bool isStream: false
        property bool isSink: true
        property var properties: ({})
        property QtObject audio: QtObject { property real volume: .64; property bool muted: false }
    }
    QaNode { id: qaOutput; description: "Studio headphones" }
    QaNode { id: qaDock; description: "USB-C Dock · DisplayPort High Definition Audio Controller, Studio Monitor 2" }
    QaNode { id: qaInput; isSink: false; description: "USB microphone" }
    QaNode { id: qaStream; isSink: false; isStream: true; properties: ({"application.name": "Music", "media.name": "After Hours"}) }
    QtObject {
        id: qaPlayer
        property string identity: "Music"
        property string trackTitle: "After Hours"
        property string trackArtist: "Night Drive"
        property string trackAlbum: "City Lights"
        property url trackArtUrl: Qt.resolvedUrl("cover.svg")
        property bool isPlaying: true
        property bool canControl: true
        property bool canGoNext: true
        property bool canTogglePlaying: true
        property bool canGoPrevious: false
        property int skips: 0
        function previous() { skips-- }
        function next() { skips++ }
        function togglePlaying() { isPlaying=!isPlaying }
    }
    function qaItem(item, name) {
        if (!item) return null
        if (item.objectName===name) return item
        for (const child of item.children ?? []) {
            const found=qaItem(child,name)
            if (found) return found
        }
        return null
    }
    IpcHandler {
        target: "ccaudioqa"
        function configure(style: string, lang: string, scale: real): void {
            Theme.sheenEnabled=false; Theme.uiStyle=style; I18n.language=lang; FontConfig.setScale(scale)
        }
        function seed(devices: bool, media: bool, readOnly: bool): void {
            root.qaDevices=devices; root.qaMedia=media; qaPlayer.canControl=!readOnly
            root.sink=devices ? qaOutput : null; root.source=devices ? qaInput : null
            root.updatePlayer()
        }
        function controls(): bool {
            try { root.qaEvent = Qt.createQmlObject("import QtTest; TestEvent {}",root.contentItem) }
            catch (_) { return false }
            return !!root.qaEvent
        }
        function press(name: string, fraction: real): bool {
            const item=root.qaItem(root.activePage, name)
            if (!item || !item.visible || !item.enabled) return false
            const page=root.activePage
            const y=item.mapToItem(page.contentItem,0,0).y
            page.contentY=Math.max(0,Math.min(y-page.height/2, page.contentHeight-page.height))
            const p=item.mapToItem(root.contentItem,item.width*fraction,item.height/2)
            return root.qaEvent.mouseClick(root.contentItem,p.x,p.y,Qt.LeftButton,Qt.NoModifier,0)
        }
        function battery(on: bool): void { root.headphoneBatteries=on ? [{name:"Studio headset",percent:82}] : [] }
        function focusControl(name: string): bool {
            const nav=root.activePage.gridNavigation
            for (let i=0;i<nav.count;i++) {
                if (nav.itemAt(i)?.objectName === name) {
                    root.navZone="content"; root.contentFocusIndex=i
                    keyHandler.forceActiveFocus(Qt.TabFocusReason)
                    return nav.itemAt(i) === root.activePage.focusedItem
                }
            }
            return false
        }
        function enter(): bool { return root.qaEvent.keyClick(Qt.Key_Return,Qt.NoModifier,0) }
        function resetScroll(): void { root.activePage.contentY=0 }
        function state(): string {
            const page=root.activePage
            const find=id=>root.qaItem(page,id)
            const endpoint=find("cc-output"), route=find("cc-device-volume-1"), hero=find("cc-media")
            if (!page || !endpoint || !hero) return "{}"
            const rect=item=>!item ? [] : [item.mapToItem(page.contentItem,0,0).x,item.mapToItem(page.contentItem,0,0).y,item.width,item.height]
            return JSON.stringify({style:Theme.renderStyle,scale:FontConfig.scale,lang:I18n.language,
                width:page.width,contentWidth:page.contentWidth,card:[panel.x,panel.y,panel.width,panel.height],
                output:!!endpoint.visible,input:!!find("cc-input").visible,battery:find("cc-battery-0")?.modelData?.percent ?? -1,section:rect(endpoint),
                choices:rect(find("cc-routes-volume")), level:rect(find("cc-level-volume")), route:rect(route),
                hasAlternate:!!route, selected:route?.selected ?? false,
                singleInputChoices:!!find("cc-routes-microphone").visible,
                sink:root.sink?.description ?? "", muted:root.sinkAudio?.muted ?? false, inputMuted:root.sourceAudio?.muted ?? false,
                volume:root.sinkAudio?.volume ?? -1, heading:find("cc-media-title").text, byline:hero.byline,
                source:find("cc-media-source").text, actions:hero.actions.map(i=>i.objectName),
                playing:root.mediaPlaying, skips:qaPlayer.skips, nav:page.gridNavigation.count})
        }
    }
"""

COVER = """<svg xmlns="http://www.w3.org/2000/svg" width="160" height="160" viewBox="0 0 160 160">
<rect width="160" height="160" fill="#19273b"/><circle cx="115" cy="50" r="34" fill="#efb875"/>
<path d="M0 95L47 63 85 105 109 88 160 118V160H0" fill="#647b79"/>
<path d="M0 124L68 95 112 131 160 114V160H0" fill="#314758"/></svg>"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class ControlCenterAudio(unittest.TestCase):
    def setUp(self):
        sh = display.BarEdgesTests("runTest")
        self.addCleanup(sh.doCleanups)
        sh.setUp()
        sh.use_fixture_stream()
        self.sh = sh
        src = Path(sh.shell).parent
        private = src.parent / "no-audio"
        sh.env.update(PIPEWIRE_RUNTIME_DIR=str(private), PIPEWIRE_REMOTE="no-fixture-server",
                      PULSE_SERVER="unix:" + str(private / "pulse"))
        for tool in ("upower", "headsetcontrol", "ddcutil", "brightnessctl", "light"):
            executable = Path(sh.env["HOME"]) / "bin" / tool
            if not executable.exists():
                executable.symlink_to("/bin/false")
        cc = src / "ControlCenter.qml"
        raw = cc.read_text()
        for old, new in [
            ("var n = Pipewire.nodes", "var n = ({ values: root.qaDevices ? [qaOutput,qaDock,qaInput,qaStream] : [] })"),
            ("var list = [root.sink, root.source]\n            var n = root.nodes || []", "var list = []\n            var n = []"),
            ("Pipewire.preferredDefaultAudioSink = node", "root.sink = node"),
            ("Pipewire.preferredDefaultAudioSource = node", "root.source = node"),
            ("var players = Mpris.players ? Mpris.players.values : []", "var players = root.qaMedia ? [qaPlayer] : []"),
        ]:
            self.assertEqual(raw.count(old), 1)
            raw = raw.replace(old, new)
        cc.write_text(raw)
        display.inject(cc, "    id: root\n", QA)
        (src / "cover.svg").write_text(COVER)
        if os.getenv("CC_AUDIO_QA_ART"):
            # Spotlight the Control Center with supported settings on a disposable
            # desktop. Never read or capture the user's wallpaper, apps or media.
            for stem, overrides in (("bar-config", {"enabled": False}), ("dock-config", {"enabled": False}),
                                    ("widget-config", {"clocksEnabled": False, "statsEnabled": False, "clockShowSeconds": False})):
                settings = json.loads((src / (stem + ".default.json")).read_text())
                (src / (stem + ".json")).write_text(json.dumps({**settings, **overrides}))
            display.inject(Path(sh.shell), "    id: rootShell\n", """
    PanelWindow {
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore; mask: Region {}
        WlrLayershell.layer: WlrLayer.Background; WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        Rectangle { anchors.fill: parent; gradient: Gradient {
            GradientStop { position: 0; color: "#28353d" }
            GradientStop { position: 1; color: "#1d2730" }
        } }
    }
""")
        self.addCleanup(self.check_logs)

    def check_logs(self):
        log = self.sh.log.read_text() if self.sh.log.exists() else ""
        affected = [l for l in log.splitlines() if any(s in l for s in ("CCAudioPage.qml", "/sound/MediaHero.qml", "/sound/Endpoint.qml"))]
        self.assertNotRegex("\n".join(affected), r"TypeError|ReferenceError|[Bb]inding loop|Cannot assign|Unable to assign|is not a type|anchors on an item")

    def qa(self, *args):
        return self.sh.call(*args, target="ccaudioqa")

    def state(self):
        return json.loads(self.qa("state"))

    def capture(self, name):
        dest = os.getenv("CC_AUDIO_QA_ART")
        if dest:
            self.qa("resetScroll")
            subprocess.run(["grim", str(Path(dest) / (name + ".png"))],
                           env=self.sh.env, capture_output=True, check=True, timeout=5)

    def test_sound_page(self):
        with self.sh.shell_session():
            self.sh.call("open", "audio", target="controlcenter")
            self.qa("seed", "true", "true", "false")
            display.until(self.state, lambda s: s.get("hasAlternate"), "production Sound page")
            # Verify bounds at both text scales, with Russian and English strings
            # and with each of the actual style policies applied.
            for style, lang, scale in itertools.product(("material", "glass", "classic"), ("ru", "en"), (1, 1.5)):
                with self.subTest(style=style, lang=lang, scale=scale):
                    self.qa("configure", style, lang, str(scale))
                    def settled(s):
                        return (s.get("style"), s.get("lang"), s.get("scale")) == (style, lang, scale) and (
                            display.within(s["level"], s["section"]) and display.within(s["route"], s["choices"])
                            and display.within(s["choices"], s["section"]) and not display.overlaps(s["level"], s["choices"]))
                    s = display.until(self.state, settled, "level and routes are separate and inside their parent")
                    self.assertEqual(s["width"], s["contentWidth"])
                    self.assertFalse(s["singleInputChoices"])
                    self.assertEqual(s["byline"], "Night Drive  ·  City Lights")
                    self.assertEqual(s["heading"], "After Hours")
                    self.assertIn("Music", s["source"])
                    self.assertEqual(s["actions"], ["cc-media-play", "cc-media-next", "cc-media-open"])
                    if lang == "ru" and style == "material":
                        self.capture(f"sound-{style}-{lang}-{scale}")
            self.qa("configure", "material", "en", "1")
            if self.qa("controls") != "true":
                self.skipTest("QtTest input events unavailable")
            self.assertEqual(self.qa("press", "cc-device-volume-1", ".5"), "true")
            self.assertTrue(self.state()["selected"])
            self.assertEqual(self.qa("focusControl", "cc-device-volume-0"), "true")
            self.assertEqual(self.qa("enter"), "true")
            self.assertEqual(self.state()["sink"], "Studio headphones")
            self.qa("battery", "true")
            self.assertEqual(self.state()["battery"], 82)
            self.qa("battery", "false")
            self.assertEqual(self.state()["battery"], -1)
            self.assertEqual(self.qa("press", "sound-mute-volume", ".5"), "true")
            self.assertTrue(self.state()["muted"])
            self.assertEqual(self.qa("press", "sound-mute-microphone", ".5"), "true")
            self.assertTrue(self.state()["inputMuted"])
            self.assertEqual(self.qa("press", "sound-level-volume", ".8"), "true")
            self.assertGreater(self.state()["volume"], .75)
            self.assertEqual(self.qa("press", "cc-media-play", ".5"), "true")
            self.assertFalse(self.state()["playing"])
            self.assertEqual(self.qa("press", "cc-media-next", ".5"), "true")
            self.assertEqual(self.state()["skips"], 1)
            self.qa("seed", "true", "true", "true")
            self.assertEqual(self.state()["actions"], ["cc-media-open"])
            self.assertEqual(self.qa("press", "cc-media-next", ".5"), "false")
            self.qa("seed", "false", "false", "false")
            empty = self.state()
            self.assertEqual(empty["heading"], "No active player")
            self.assertFalse(empty["output"] or empty["input"])
            self.assertEqual(empty["nav"], 2)  # open player + open sound panel


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
