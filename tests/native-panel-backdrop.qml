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
        visible: true
        anchors { top: !overlay.edgeOnly; bottom: true; left: !overlay.edgeOnly; right: true }
        implicitWidth: 420
        implicitHeight: 320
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
        }
    }

    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            const s = backdrop.qaSnapshot()
            // Wait for the requested native window configure and Qt's layout
            // polish rather than relying on a slow CI runner finishing in a
            // single timer turn. A wrong state is still asserted after timeout.
            const ready = fixture.step === 1 ? s.ready && fixture.equalRect(s.rect, [90,60,220,118])
                : fixture.step === 2 ? s.ready && fixture.equalRect(s.rect, [116,66,198,106])
                : fixture.step === 5 ? s.ready && fixture.equalRect(s.anchors, [false,false,true,true])
                : fixture.step === 0 || !s.engaged && !s.window
            if (!ready && fixture.attempts++ < 25) return
            fixture.attempts = 0
            switch (fixture.step++) {
            case 0:
                fixture.check(!s.engaged && !s.window, "fallback creates no native layer")
                overlay.requestNative = true
                break
            case 1:
                fixture.check(s.engaged && s.ready && s.passive, "active bounded passive layer")
                fixture.check(s.namespace === "fenestra-liquid-glass-v2-r24", "namespace selected before mapping")
                fixture.check(fixture.equalRect(s.rect, [90,60,220,118]), "initial rectangle " + JSON.stringify(s))
                fixture.check(fixture.equalRect(s.margins, [90,60,0,0]), "top-left margins")
                fixture.check(fixture.equalRect(s.anchors, [true,true,false,false]), "top-left anchors")
                shifted.x += 15
                card.scale = 0.9
                break
            case 2:
                fixture.check(s.engaged && fixture.equalRect(s.rect, [116,66,198,106]), "ancestor transform and scale " + JSON.stringify(s))
                card.x = -200
                break
            case 3:
                fixture.check(!s.engaged && !s.window, "offscreen geometry falls back, no leaked layer")
                card.x = 10
                card.opacity = 0
                break
            case 4:
                fixture.check(!s.engaged && !s.window, "zero-opacity close releases layer")
                card.scale = 1
                card.opacity = 1
                overlay.edgeOnly = true
                break
            case 5:
                fixture.check(s.engaged && s.ready && s.passive, "bottom-right host active")
                fixture.check(fixture.equalRect(s.anchors, [false,false,true,true]), "bottom-right anchors")
                fixture.check(fixture.equalRect(s.margins, [0,0,overlay.width-325,overlay.height-178]), "matching host's anchored edge margins " + JSON.stringify(s))
                overlay.requestNative = false
                break
            case 6:
                fixture.check(!s.engaged && !s.window, "disable releases the layer immediately")
                if (!fixture.failed) console.log("NATIVE_PANEL_GEOMETRY_OK")
                Qt.quit()
                break
            }
        }
    }
}
