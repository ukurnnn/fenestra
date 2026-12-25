pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../shell"

// A real layer-shell mapping fixture, deliberately running against Sway. It
// exercises the window geometry and input contract of the native adapter;
// it cannot reproduce Niri's optical effect or certify GPU appearance.
ShellRoot {
    id: fixture
    property int step: 0
    property bool failed: false
    property int attempts: 0
    function check(condition, message) {
        if (!condition) {
            failed = true
            console.error("NATIVE_PANEL_FAIL " + message)
        }
    }
    function equalRect(rect, expected) {
        return rect.length === 4 && rect.every((value, i) => value === expected[i])
    }
    PanelWindow {
        id: overlay
        property bool requestNative: false
        property bool edgeOnly: false
        property bool legacy: true
        property bool logicalPresentation: true
        visible: true
        anchors { top: !overlay.edgeOnly; bottom: true; left: !overlay.edgeOnly; right: true }
        implicitWidth: 420
        implicitHeight: 320
        margins { left: 13; top: 17; right: 19; bottom: 23 }
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "fenestra-test-overlay"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}

        Item {
            id: shifted
            x: 80; y: 30
            Item {
                id: card
                width: 220; height: 118
                x: 10; y: 30
                transformOrigin: Item.Center
                Rectangle { anchors.fill: parent; radius: 24; color: "#801e1e2e" }
            }
        }
        NativePanelBackdrop {
            id: backdrop
            host: overlay
            target: card
            cornerRadius: 24
            requested: overlay.requestNative
            legacySettings: overlay.legacy
            presenting: overlay.logicalPresentation && card.opacity > 0
        }
    }

    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            const s = backdrop.qaSnapshot()
            // Wait for the requested native window configure and Qt's layout
            // polish rather than relying on a slow CI runner finishing in a
            // single timer turn. A wrong state is still asserted after timeout.
            const settledRect = fixture.equalRect(s.rect, [90,60,220,118])
            const ready = fixture.step === 1 ? s.ready && settledRect && s.namespace === "fenestra-controlcenter-glass"
                : fixture.step === 2 ? s.ready && settledRect && s.namespace === "fenestra-liquid-glass-v2-r24"
                : fixture.step === 3 ? s.ready && fixture.equalRect(s.rect, [116,66,198,106]) && s.namespace === "fenestra-liquid-glass-v2-r22"
                : fixture.step === 6 ? s.ready && fixture.equalRect(s.anchors, [false,false,true,true])
                : fixture.step === 0 || !s.engaged && !s.window && !s.requested
            if (!ready && fixture.attempts++ < 25) return
            fixture.attempts = 0
            switch (fixture.step++) {
            case 0:
                fixture.check(!s.engaged && !s.window, "fallback creates no native layer")
                overlay.requestNative = true
                break
            case 1:
                fixture.check(s.engaged && s.ready && s.passive, "active bounded passive layer")
                fixture.check(s.namespace === "fenestra-controlcenter-glass", "legacy namespace mapped before capability upgrade")
                fixture.check(fixture.equalRect(s.rect, [90,60,220,118]), "initial rectangle " + JSON.stringify(s))
                fixture.check(fixture.equalRect(s.margins, [103,77,0,0]), "top-left margins include host")
                fixture.check(fixture.equalRect(s.anchors, [true,true,false,false]), "top-left anchors")
                overlay.legacy = false
                break
            case 2:
                fixture.check(s.engaged && s.ready && s.passive && settledRect, "v2 upgrade remaps while still visible")
                fixture.check(s.namespace === "fenestra-liquid-glass-v2-r24", "old namespace was retired")
                shifted.x += 15
                card.scale = 0.9
                break
            case 3:
                fixture.check(s.engaged && s.ready && fixture.equalRect(s.rect, [116,66,198,106]), "ancestor transform and scale " + JSON.stringify(s))
                fixture.check(s.namespace === "fenestra-liquid-glass-v2-r22", "scaled optical radius updates native geometry")
                fixture.check(fixture.equalRect(s.margins, [129,83,0,0]), "transformed host margins")
                card.x = -200
                break
            case 4:
                fixture.check(!s.engaged && !s.window && !s.requested, "offscreen geometry falls back, no leaked layer")
                card.x = 10
                overlay.logicalPresentation = false
                break
            case 5:
                fixture.check(card.opacity === 1 && !s.engaged && !s.window && !s.requested, "logical close releases native plate even though its old optical opacity was one")
                card.scale = 1
                overlay.logicalPresentation = true
                overlay.edgeOnly = true
                break
            case 6:
                fixture.check(s.engaged && s.ready && s.passive, "bottom-right host active")
                fixture.check(fixture.equalRect(s.anchors, [false,false,true,true]), "bottom-right anchors")
                fixture.check(fixture.equalRect(s.margins, [0,0,overlay.width-325+19,overlay.height-178+23]), "matching host's anchored edge margins " + JSON.stringify(s))
                overlay.requestNative = false
                break
            case 7:
                fixture.check(!s.engaged && !s.window && !s.requested, "disable releases the layer immediately")
                if (!fixture.failed) console.log("NATIVE_PANEL_GEOMETRY_OK")
                Qt.quit()
                break
            }
        }
    }
}
