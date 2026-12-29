"""Guard real Colors/Theme Studio nested reading cards and their Settings API."""
import itertools
import json
import math
import os
from pathlib import Path
import re
import unittest

import test_bar_edges_ipc as display

SHELL = Path(__file__).resolve().parents[1] / "shell"


class SettingsPageContractTests(unittest.TestCase):
    def test_settings_page_cc_members_exist(self):
        # Pages receive the real ControlCenter instance through `cc`. QML's
        # dynamic var access otherwise silently turns an absent color into white.
        def members(source, indent):
            prefix = "^" + " " * indent
            return set(re.findall(prefix + r"(?:readonly\s+)?property\s+[\w<>.?]+\s+(\w+)", source, re.M)) | set(
                re.findall(prefix + r"function\s+(\w+)\s*\(", source, re.M))

        declared = members((SHELL / "ControlCenter.qml").read_text(), 4)
        desktop = (SHELL / "shell.qml").read_text()
        instance = desktop.split("    ControlCenter {\n", 1)[1].split("\n    Osd {", 1)[0]
        declared |= members(instance, 8) | {"visible", "screen"}  # inherited PanelWindow properties
        missing = []
        for path in sorted((SHELL / "controlcenter").rglob("*.qml")):
            refs = set(re.findall(r"\bcc\??\.(\w+)", path.read_text()))
            missing.extend((path.name, name) for name in sorted(refs - declared))
        self.assertEqual(missing, [], "Undefined Settings page API members")


PAGE_HELPERS = '''
    function qaRGBA(c) { return [c.r,c.g,c.b,c.a] }
    function qaGroup(card, texts) {
        return {fill:qaRGBA(card.color), visible:card.visible, size:[card.width,card.height],
            inks:texts.filter(item => item instanceof Text && item.visible && item.text !== "")
                .map(item => ({text:item.text, rgba:qaRGBA(item.color)}))}
    }
'''
COLORS_HOOK = PAGE_HELPERS + '''
    function qaReadingGroups() {
        const slider = glassTuneCol.children.find(item => "minVal" in item)
        const labels = slider ? slider.children.filter(item => item instanceof Text) : []
        const notes = glassTuneCol.children.filter(item => item instanceof Text)
        return [qaGroup(glassTuneCol.parent, labels.concat(notes)),
                qaGroup(curSchemeCol.parent, curSchemeCol.children.filter(item => item instanceof Text))]
    }
'''
STUDIO_HOOK = PAGE_HELPERS + '''
    function qaReadingGroups() {
        const copy = introduction.children.find(item => item instanceof Column)
        return [qaGroup(introduction.parent, copy ? copy.children : [])]
    }
'''
CENTER_HOOK = '''
    IpcHandler {
        target: "settingsgroupsqa"
        function configure(style: string, light: bool): void {
            Theme.studioDraft = null
            Theme.sheenEnabled = false
            Theme.motionProfile = "reduced"
            Theme.uiStyle = style
            Theme.glassOpacity = .5
            Theme.glassAdaptive = false
            Theme.matugenColors = light
                ? {bg:"#f4f1f8",surface:"#e5dfeb",surface1:"#d8d0e0",fg:"#24212a",fgMuted:"#51495b",accent:"#76559d",accent2:"#665a80"}
                : {bg:"#1e1e2e",surface:"#313244",surface1:"#45475a",fg:"#cdd6f4",fgMuted:"#a6adc8",accent:"#89b4fa",accent2:"#b4befe"}
        }
        function compose(): void {
            root.activePage.composing = true
            root.stageStudioPreview({style:"glass",fontScale:1.25})
        }
        function snapshot(): string {
            if (!root.visible || !root.activePage || !root.activePage.qaReadingGroups) return "{}"
            const rgba = c => [c.r,c.g,c.b,c.a]
            return JSON.stringify({page:root.currentPage, style:Theme.renderStyle,
                light:Theme.materialLight, adaptive:Theme.glassAdaptive, opacity:Theme.glassOpacity,
                native:root.useGlassLayer, groupFill:rgba(root.groupFill), chipFill:rgba(Theme.chipFill),
                pigment:rgba(panel.glassFace), dirty:Theme.studioDraft !== null,
                composing:root.activePage.composing ?? false,
                cards:root.activePage.qaReadingGroups()})
        }
    }
'''


def over(fg, bg):
    """Straight-alpha RGB composition of the actual nested card and panel."""
    return [fg[i] * fg[3] + bg[i] * (1 - fg[3]) for i in range(3)]


def luminance(rgb):
    def linear(channel):
        return channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4
    return sum(weight * linear(channel) for weight, channel in zip((.2126, .7152, .0722), rgb))


def contrast(a, b):
    levels = sorted((luminance(a), luminance(b)))
    return (levels[1] + .05) / (levels[0] + .05)


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires an isolated Wayland/qs session")
class SettingsGroupFillTests(unittest.TestCase):
    def test_colors_and_theme_studio_cards_remain_readable(self):
        fixture = display.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        fixture.use_fixture_stream()
        fixture.env["FENESTRA_NIRI_GLASS"] = "0"
        shell = Path(fixture.shell).parent
        display.inject(shell / "ControlCenter.qml", "    id: root\n", CENTER_HOOK)
        display.inject(shell / "controlcenter/CCColorsPage.qml", "    id: pageColors\n", COLORS_HOOK)
        display.inject(shell / "controlcenter/CCThemeStudioPage.qml", "    id: studio\n", STUDIO_HOOK)
        call = lambda *args: fixture.call(*args, target="settingsgroupsqa")
        snapshot = lambda: json.loads(call("snapshot"))

        def group_check(state):
            self.assertEqual(state["adaptive"], False)
            self.assertEqual(state["opacity"], .5)
            for card in state["cards"]:
                self.assertEqual(card["fill"], state["groupFill"], state)
                self.assertTrue(all(isinstance(v, (int, float)) and math.isfinite(v) for v in card["fill"]), state)
                if state["style"] != "glass":
                    self.assertEqual(card["fill"], state["chipFill"], state)
                    continue
                self.assertTrue(card["visible"] and min(card["size"]) > 0, state)
                self.assertGreater(card["fill"][3], 0, state)
                self.assertLess(card["fill"][3], 1, "A nested glass group must not become an opaque default-white rectangle")
                self.assertTrue(card["inks"], state)
                for pole in (0, 1):
                    back = over(card["fill"], over(state["pigment"], [pole] * 3))
                    for ink in card["inks"]:
                        self.assertGreaterEqual(contrast(over(ink["rgba"], back), back), 4.5,
                                                (state["page"], state["light"], pole, ink, card["fill"], back))

        with fixture.shell_session():
            for light, style in itertools.product((False, True), ("glass", "classic", "material")):
                call("configure", style, str(light).lower())
                for route, count in (("colors", 2), ("studio", 1)):
                    with self.subTest(light=light, style=style, page=route):
                        fixture.call("open", route, target="controlcenter")
                        state = display.until(snapshot, lambda s: s.get("page") == route and s.get("style") == style
                                              and s.get("light") == light and len(s.get("cards", [])) == count
                                              and all(min(c["size"]) > 0 or not c["visible"] for c in s["cards"]), route)
                        group_check(state)
            # A real unsaved Studio draft also reuses the introduction group.
            call("configure", "classic", "false")
            fixture.call("open", "studio", target="controlcenter")
            display.until(snapshot, lambda s: s.get("page") == "studio" and s.get("style") == "classic", "studio before draft")
            call("compose")
            state = display.until(snapshot, lambda s: s.get("page") == "studio" and s.get("style") == "glass"
                                  and s.get("dirty") and s.get("composing"), "studio draft")
            group_check(state)
