"""Private PipeWire-shaped objects at the I/O boundary; never touch real devices."""
import itertools
import json
import os
from pathlib import Path
import subprocess
import time
import unittest

import test_bar_edges_ipc as display


AUDIO = """
    property bool qaAvailable: true
    component QaNode: QtObject {
        property string description: ""
        property string nickname: ""
        property string name: description
        property bool isStream: false
        property bool isSink: true
        property bool ready: true
        property var properties: ({})
        property QtObject audio: QtObject { property real volume: .62; property bool muted: false }
    }
    QaNode { id: qaHeadphones; description: "Studio headphones" }
    QaNode { id: qaSpeakers; description: "Desk speakers" }
    QaNode { id: qaMic; isSink: false; description: "USB microphone"; Component.onCompleted: audio.volume=.38 }
    QaNode { id: qaMusic; isStream: true; isSink: false; description: "Music"; properties: ({"application.name":"Music", "media.name":"Night Walk"}) }
    property var qaEvent: null
    function qaFind(item, name) {
        if (item.objectName === name) return item
        for (const child of item.children ?? []) {
            const match = qaFind(child, name)
            if (match) return match
        }
        return null
    }
    function qaRect() { return [Math.floor(card.x), Math.floor(card.y), Math.ceil(card.width), Math.ceil(card.height)] }
    IpcHandler {
        target: "audiosurfaceqa"
        function configure(style: string, light: bool, scale: real, edge: string): void {
            Theme.sheenEnabled=false; Theme.uiStyle=style; I18n.language = "en"
            FontConfig.setScale(scale); BarConfig.setPosition(edge)
            Theme.matugenColors = light
              ? Object.assign({},Theme.fallbackColors,{bg:"#f4f4ed",surface:"#e5e9e1",surface1:"#d8e2d9",fg:"#15241e",fgMuted:"#43584c",accent:"#176a52",accent2:"#526491",red:"#a32a39",green:"#245e41"})
              : Object.assign({},Theme.fallbackColors,{bg:"#18221f",surface:"#23302b",surface1:"#314239",fg:"#edf2e8",fgMuted:"#bbc9bd",accent:"#9cd9b6",accent2:"#a8bbde",red:"#ffb3ad",green:"#a4d5b3"})
        }
        function seed(present: bool): void {
            root.qaAvailable=present
            root.sink=present ? qaHeadphones : null
            root.source=present ? qaMic : null
        }
        function endpointContrast(): real {
            let minimum=21
            for (const id of ["sound-output-card","sound-input-card"]) {
                const endpoint=root.qaFind(card,id)
                if (!endpoint || !endpoint.visible) return 0
                const l=Theme.luminance(endpoint.color)
                for (const ink of [endpoint.ink,endpoint.softInk,endpoint.coloredInk]) {
                    const t=Theme.luminance(ink)
                    minimum=Math.min(minimum,(Math.max(l,t)+.05)/(Math.min(l,t)+.05))
                }
            }
            return minimum
        }
        function controls(): bool {
            try { root.qaEvent = Qt.createQmlObject("import QtTest; TestEvent {}", root.contentItem) }
            catch (_) { return false }
            return !!root.qaEvent
        }
        function press(name: string): bool {
            const item = root.qaFind(card, name)
            if (!item || !item.visible || !item.enabled) return false
            const pt = item.mapToItem(root.contentItem, item.width / 2, item.height / 2)
            return root.qaEvent.mouseClick(root.contentItem, pt.x, pt.y, Qt.LeftButton, Qt.NoModifier, 0)
        }
        function focus(name: string): bool {
            const item = root.qaFind(card, name)
            if (!item || !item.visible || !item.enabled) return false
            item.forceActiveFocus(Qt.TabFocusReason)
            return item.activeFocus
        }
        function key(name: string): bool {
            return root.qaEvent.keyClick(({right:Qt.Key_Right,home:Qt.Key_Home,end:Qt.Key_End,
                space:Qt.Key_Space,plus:Qt.Key_Plus,enter:Qt.Key_Return,escape:Qt.Key_Escape})[name], Qt.NoModifier, 0)
        }
        function language(code: string): void { I18n.language = code }
        function state(): string {
            return JSON.stringify({opened:root.visible && !root.closing, progress:root.revealProgress,
                battery:root.headphoneBatteries[0]?.percent ?? -1,
                batteryName:root.headphoneBatteries[0]?.name ?? "",
                rect:root.qaRect(), screen:[root.width,root.height], sink:root.sink?.description ?? "",
                out:root.sinkAudio?.volume ?? -1, muted:root.sinkAudio?.muted ?? false,
                inputs:root.inputNodes().length, streams:root.streamNodes().length, micMuted:!!root.sourceAudio?.muted,
                streamVolume:qaMusic.audio.volume, streamMuted:qaMusic.audio.muted,
                page:("page" in root ? root.page : ""), style:Theme.renderStyle, light:Theme.materialLight,
                scale:FontConfig.scale, edge:root.barEdge, viewport:[flick.width,flick.height], content:flick.contentHeight})
        }
    }
"""

OSD = """
    IpcHandler {
        target: "soundosdqa"
        function presentQa(kind: string, level: int, muted: bool): void {
            const value=level; const names={volume:"Volume",brightness:"Brightness",microphone:"Microphone",layout:"Layout: English"}
            const icons={volume:"󰕾",brightness:"󰃟",microphone:"󰍬",layout:"󰌌"}
            root.showOsd({kind:kind,icon:icons[kind],value:value,muted:muted,label:value>=0 ? names[kind]+": "+value+"%" : names[kind]})
        }
        function state(): string {
            return JSON.stringify({visible:root.visible, value:root.value, role:("kind" in root ? root.kind : ""),
                title:("title" in root ? root.title : root.label), level:("hasLevel" in root ? root.hasLevel : root.value>=0), rect:[Math.floor(pill.x),Math.floor(root.screen.height-root.height+pill.y),Math.ceil(pill.width),Math.ceil(pill.height)]})
        }
    }
"""

# Production bar handlers and brightness/layout signals, without real routes,
# backlight, or external commands.
PRODUCERS = """
    IpcHandler {
        target: "soundproducerqa"
        function emitSample(kind: string): void {
            if (kind === "volume") {
                volRow.sinkAudio = {volume:.57, muted:false}
                volRow.showSinkOsd()
            } else if (kind === "microphone") {
                volRow.sourceAudio = {volume:.39, muted:true}
                volRow.showSourceOsd(true)
            } else if (kind === "brightness") {
                BrightnessService.backend = "fixture"
                BrightnessService.available = true
                rootShell._brightnessOsdReady = true
                BrightnessService.current = 46
            } else if (kind === "layout") {
                if (!NiriService.streamConnected) {
                    NiriService.handleNiriEvent({WorkspacesChanged:{workspaces:[]}})
                    NiriService.handleNiriEvent({KeyboardLayoutsChanged:{
                        keyboard_layouts:{current_idx:0,names:["English","Russian"]}}})
                }
                NiriService.handleNiriEvent({KeyboardLayoutSwitched:{idx:NiriService.keyboardLayoutIdx === 1 ? 0 : 1}})
            }
        }
        function legacyEvent(): void { osd.showOsd({icon:"?",label:"Unrecognized output",value:3,maxValue:5}) }
    }
"""

# Test-only solid backdrop. Never read or change the login wallpaper.
BACKDROP = """
    PanelWindow {
        anchors { left: true; right: true; top: true; bottom: true }
        WlrLayershell.layer: WlrLayer.Background
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}
        color: "#354440"
    }
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class SoundSurfaceTests(unittest.TestCase):
    def setUp(self):
        sh = display.BarEdgesTests("runTest")
        self.addCleanup(sh.doCleanups)
        sh.setUp()
        sh.use_fixture_stream()
        self.sh = sh
        src = Path(sh.shell).parent
        private = Path(sh.env["HOME"]) / "audio-runtime"
        private.mkdir(mode=0o700)
        sh.env.update(PIPEWIRE_RUNTIME_DIR=str(private), PIPEWIRE_REMOTE="pipewire-fixture",
                      PULSE_SERVER="unix:" + str(private / "pulse"), PULSE_RUNTIME_PATH=str(private))
        # Never probe the host's backlight. Feed state through the existing
        # service notification, not through brightnessctl, sysfs, or a setter.
        backlight = src / "BrightnessService.qml"
        raw = backlight.read_text()
        discovery = "Component.onCompleted: refresh()"
        self.assertIn(discovery, raw)
        backlight.write_text(raw.replace(discovery, "Component.onCompleted: ready = true", 1))
        # Preserve the production graph filters and routing guards. Only the
        # node inventory, native tracker and preferred-route writes are fixtures.
        audio = src / "AudioPopup.qml"
        raw = audio.read_text()
        for old, new in [
            ("var n = Pipewire.nodes", "var n = ({ values: root.qaAvailable ? [qaHeadphones,qaSpeakers,qaMic,qaMusic] : [] })"),
            ("var list = [root.sink, root.source]\n            var n = root.nodes || []",
             "var list = []\n            var n = []"),
            ("Pipewire.preferredDefaultAudioSink = node", "root.sink = node"),
            ("Pipewire.preferredDefaultAudioSource = node", "root.source = node"),
        ]:
            self.assertEqual(raw.count(old), 1)
            raw = raw.replace(old, new)
        audio.write_text(raw)
        display.inject(audio, "    id: root\n", AUDIO)
        osd = src / "Osd.qml"
        osd.write_text(osd.read_text().replace("import QtQuick\n", "import QtQuick\nimport Quickshell.Io\n", 1))
        display.inject(osd, "    id: root\n", OSD)
        display.inject(Path(sh.shell), '    id: rootShell\n', PRODUCERS)
        if os.getenv("AUDIO_QA_ART"):
            display.inject(Path(sh.shell), '    id: rootShell\n', BACKDROP)
        self.addCleanup(self.assert_surface_logs)
        binpath = Path(sh.env["HOME"]) / "bin"
        for tool in ("upower", "headsetcontrol", "ddcutil", "brightnessctl", "light"):
            executable = binpath / tool
            if not executable.exists():
                executable.symlink_to("/bin/false")

    def assert_surface_logs(self):
        if self.sh.log.is_file():
            lines = [line for line in self.sh.log.read_text().splitlines() if any(
                name in line for name in ("AudioPopup.qml", "Osd.qml", "EndpointCard.qml",
                                          "RouteList.qml", "SoundGlyph.qml"))]
            self.assertNotRegex("\n".join(lines), r"TypeError|ReferenceError|Binding loop|Cannot assign|Unable to assign")

    def audio(self, *args):
        return self.sh.call(*args, target="audiosurfaceqa")

    def osd(self, *args):
        return self.sh.call(*args, target="soundosdqa")

    def state(self):
        return json.loads(self.audio("state"))

    def capture(self, name, rect):
        dest = os.getenv("AUDIO_QA_ART")
        if not dest:
            return
        x, y, w, h = rect
        # Capture the composited UI with 12px of context, not a reconstruction.
        # The bar stays mapped when the audio panel closes to show an OSD.
        sw, sh = self.sh.state()["screen"]
        x1, y1 = max(0, x-12), max(0, y-12)
        w1, h1 = min(sw-x1, x+w+12-x1), min(sh-y1, y+h+12-y1)
        subprocess.run(["grim", "-g", f"{x1},{y1} {w1}x{h1}", str(Path(dest) / (name+".png"))],
                       check=True, capture_output=True, env=self.sh.env, timeout=6)

    def test_present_and_missing_routes_and_osd(self):
        sh = self.sh
        with sh.shell_session():
            self.audio("configure", "material", "false", "1", "top")
            self.audio("seed", "true")
            sh.call("toggle", target="audiopopup")
            s = display.until(self.state, lambda s: s["opened"] and s["progress"] == 1, "sound opens")
            self.assertEqual((s["sink"], s["inputs"], s["streams"]), ("Studio headphones", 1, 1))
            self.capture("01-sound", s["rect"])
            self.audio("seed", "false")
            display.until(self.state, lambda s: s["out"] == -1 and s["streams"] == 0, "disconnect")
            time.sleep(.15)
            self.capture("02-no-devices", self.state()["rect"])
            sh.call("toggle", target="audiopopup")
            for kind, number in (("volume", 62), ("brightness", 42), ("microphone", 38), ("layout", -1)):
                self.osd("presentQa", kind, str(number), "true" if kind == "microphone" else "false")
                display.until(lambda: json.loads(self.osd("state")),
                              lambda s: s["visible"] and s["value"] == number, "feedback")
                time.sleep(.1)
                self.capture("03-"+kind, json.loads(self.osd("state"))["rect"])

    def test_headset_probe_reuses_fresh_reading_until_sink_changes(self):
        sh = self.sh
        home = Path(sh.env["HOME"])
        tool = home / "bin/headsetcontrol"
        tool.unlink()  # replace the fixture symlink, never write through it
        tool.write_text('#!/bin/sh\necho probe >> "$HOME/probes"\necho "Battery: 82%"\n')
        tool.chmod(0o755)
        pactl = home / "bin/pactl"
        pactl.unlink()
        pactl.write_text('#!/bin/sh\ncase "$*" in\n'
                         '  "list sinks") cat "$HOME/sinks" ;;\n'
                         '  get-default-sink) echo usb ;;\nesac\n')
        pactl.chmod(0o755)
        sinks = home / "sinks"
        sinks.touch()
        with sh.shell_session():
            self.audio("seed", "true")
            sh.call("toggle", target="audiopopup")
            display.until(self.state, lambda s: s["battery"] == 82, "initial battery")
            sh.call("toggle", target="audiopopup")
            display.until(self.state, lambda s: not s["opened"] and s["progress"] == 0, "sound closes")
            sinks.write_text("Sink #1\n Name: usb\n Description: USB Headset\n bluetooth.battery.percentage: 47%\n")
            sh.call("toggle", target="audiopopup")
            state = display.until(self.state, lambda s: s["opened"] and s["progress"] == 1, "sound reopens")
            self.assertEqual(state["battery"], 82)
            self.assertEqual((home / "probes").read_text().splitlines(), ["probe"])
            self.audio("seed", "false")
            state = display.until(self.state, lambda s: s["battery"] == 47, "sink change invalidates cached battery")
            self.assertEqual(state["batteryName"], "USB Headset")

    def test_device_selection_keyboard_mutes_levels_and_feedback(self):
        with self.sh.shell_session():
            self.audio("configure", "material", "false", "1", "top")
            self.audio("seed", "true")
            self.sh.call("toggle", target="audiopopup")
            display.until(self.state, lambda s: s["opened"] and s["progress"] == 1, "mapped")
            if self.audio("controls") != "true":
                self.skipTest("QtTest needed for pointer and keyboard events")
            self.assertEqual(self.audio("press", "sound-mute-volume"), "true")
            self.assertTrue(self.state()["muted"])
            self.assertEqual(self.audio("focus", "sound-mute-microphone"), "true")
            self.assertEqual(self.audio("key", "space"), "true")
            self.assertTrue(self.state()["micMuted"])
            self.assertEqual(self.audio("focus", "sound-level-volume"), "true")
            for key, level in (("right", .67), ("home", 0), ("end", 1)):
                self.assertEqual(self.audio("key", key), "true")
                self.assertAlmostEqual(self.state()["out"], level, places=5)
            self.assertEqual(self.audio("focus", "sound-stream-0"), "true")
            self.assertEqual(self.audio("key", "plus"), "true")
            self.assertAlmostEqual(self.state()["streamVolume"], .67)
            self.assertEqual(self.audio("key", "space"), "true")
            self.assertTrue(self.state()["streamMuted"])
            self.assertEqual(self.audio("press", "sound-tab-devices"), "true")
            self.assertEqual(self.state()["page"], "devices")
            self.assertEqual(self.audio("focus", "sound-route-volume-1"), "true")
            self.assertEqual(self.audio("key", "enter"), "true")
            self.assertEqual(self.state()["sink"], "Desk speakers")
            self.capture("04-devices", self.state()["rect"])
            self.assertEqual(self.audio("key", "escape"), "true")
            display.until(self.state, lambda s: not s["opened"], "Esc closes")
            for kind, value, muted, title in (("volume", 62, False, "Volume"),
                    ("brightness", 42, False, "Brightness"), ("microphone", 38, True, "Mic muted"),
                    ("layout", -1, False, "Layout: English")):
                self.osd("presentQa", kind, str(value), str(muted).lower())
                state = json.loads(self.osd("state"))
                self.assertEqual((state["role"], state["title"], state["level"]), (kind, title, value >= 0))

    def test_all_styles_modes_scales_and_edges(self):
        with self.sh.shell_session():
            self.audio("seed", "true")
            for style, light, scale, edge in itertools.product(
                    ("glass", "material", "classic"), (False, True), (1, 1.5), display.EDGES):
                with self.subTest(style=style, light=light, scale=scale, edge=edge):
                    self.audio("configure", style, str(light).lower(), str(scale), edge)
                    if not self.state()["opened"]:
                        self.sh.call("toggle", target="audiopopup")
                    state = display.until(self.state,
                            # A new layer-shell configure can briefly report the old/zero
                            # popup geometry even after the style animation completed.
                            # Keep the existing size assertions, but wait for the real frame.
                            lambda s: s["opened"] and s["progress"] == 1 and (s["style"], s["light"], s["scale"], s["edge"]) ==
                                        (style, light, scale, edge)
                                      and display.within(s["rect"], [0, 0, *s["screen"]])
                                      and s["viewport"][0] > 150 and s["viewport"][1] > 70
                                      and s["content"]+1 >= s["viewport"][1], "appearance committed and geometry ready")
                    self.assertTrue(display.within(state["rect"], [0, 0, *state["screen"]]))
                    self.assertGreater(state["viewport"][0], 150)
                    self.assertGreater(state["viewport"][1], 70)
                    self.assertGreaterEqual(state["content"]+1, state["viewport"][1])
                    if edge == "right":
                        self.assertGreaterEqual(float(self.audio("endpointContrast")), 4.5)
                    if scale == 1.5 and edge == "right":
                        self.capture(f"05-{style}-{'light' if light else 'dark'}-150", state["rect"])
            self.audio("language", "ru")
            self.osd("presentQa", "microphone", "38", "true")
            self.assertEqual(json.loads(self.osd("state"))["title"], "Микрофон выключен")

    def test_existing_volume_brightness_and_keyboard_producers(self):
        with self.sh.shell_session():
            self.audio("configure", "material", "false", "1", "top")
            for kind, value in (("volume", 57), ("microphone", 39), ("brightness", 46), ("layout", -1)):
                self.sh.call("emitSample", kind, target="soundproducerqa")
                result = display.until(lambda: json.loads(self.osd("state")),
                                       lambda s: s["visible"] and s["role"] == kind, kind)
                self.assertEqual(result["value"], value)
            self.sh.call("legacyEvent", target="soundproducerqa")
            result = json.loads(self.osd("state"))
            self.assertEqual((result["role"], result["title"], result["value"]),
                             ("", "Unrecognized output", 3))
