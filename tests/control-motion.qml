// Quickshell + the actual controls. All pages, settings and inputs are synthetic.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../shell"
import "../shell/controlcenter"

ShellRoot {
    Window {
        width: 400; height: 240; visible: true
        Item {
            id: host
            property string currentPage: "a"
            property var loadedPages: ({ a: true, b: true })
            width: 400
            height: 240
            CCPageLoader { id: a; controller: host; pageId: "a"; pageUrl: Qt.resolvedUrl("SamplePage.qml") }
            CCPageLoader { id: b; controller: host; pageId: "b"; pageUrl: Qt.resolvedUrl("SamplePage.qml") }
            CCTile {
                id: tile
                property int clicks: 0
                onClicked: ++clicks
                width: 100; height: 60; text: "Test"
            }
            MiniRing { id: ring; visible: false; value2: 0 }
            CCSwitch { id: toggle; width: 160; text: "Test" }
            CCSearchResult { id: row; width: 120; title: "Test"; detail: ""; selected: false }
        }
    }
    Timer {
        id: probe
        property int step: 0
        property double deadline: Date.now() + 4500
        readonly property MaterialPress wave: tile.children.find(c => c instanceof MaterialPress)
        interval: 12
        running: true
        repeat: true
        function check(ok, label) {
            if (!ok) {
                running = false
                console.error("MOTION_FAIL", step, label)
                Qt.quit()
            }
        }
        onTriggered: {
            if (Date.now() > deadline) { check(false, "deadline"); return }
            if (step === 0) {
                if (!a.item || !b.item || !Theme.materialMotion) return
                check(a.opacity === 1 && b.opacity === 0 && !b.enabled, "initial pages")
                ring.value = 0.4
                ring.value2 = 0.7
                check(ring.shownValue === 0.4 && ring.shownValue2 === 0.7, "hidden meters snap to samples")
                ring.visible = true
                ring.value = 0.9
                ring.value2 = 0.2
                check(ring.shownValue !== 0.9 && ring.shownValue2 !== 0.2, "visible meters animate")
                check(!wave.active && wave.item === null, "ripple lazy until press")
                tile.keyboardFocused = true
                tile.activate()
                check(tile.clicks === 1 && tile.down && tile.border.width === Theme.focusWidth, "keyboard activation")
                check(wave.item !== null && wave.item.pressed, "keyboard ripple")
                toggle.checked = true
                row.selected = true
                host.currentPage = "b"
                check(b.enabled && !a.enabled && b.opacity === 0 && b.scale < 1, "material entrance")
            } else if (step === 1) {
                if (b.opacity <= 0.15) return
                check(b.opacity < 1 && b.scale < 1, "observed partial entrance")
                const opacity = b.opacity, scale = b.scale
                host.currentPage = "a"
                check(!b.enabled && b.opacity === opacity && b.scale === scale, "interrupted exit starts in place")
                host.currentPage = "b"
                check(b.enabled && b.opacity === opacity && b.scale === scale, "immediate reversal starts in place")
            } else if (step === 2) {
                if (b.opacity !== 1) return
                check(!a.visible && b.scale === 1 && !tile.down && (!wave.item || !wave.item.pressed), "settled after reversal")
                check(toggle.checked && row.selection === 1, "checked and selected")
                host.currentPage = "a"
                Theme.sheenEnabled = false
                check(!wave.active && a.opacity === 1 && b.opacity === 0 && a.scale === 1, "reduced during transition")
                tile.activate()
                check(tile.clicks === 2 && !tile.down && !wave.active, "instant reduced activation")
                tile.enabled = false
                tile.activate()
                check(tile.clicks === 2, "disabled activation ignored")
                tile.enabled = true
                Theme.uiStyle = "glass"
                Theme.sheenEnabled = true
                host.currentPage = "b"
                check(b.scale === 1 && b.transform[0].y === 6 && !wave.active, "glass entrance")
            } else if (step === 3) {
                if (b.opacity <= 0) return
                check(b.opacity < 1 && b.transform[0].y > 0 && b.transform[0].y < 6, "glass travel")
                host.visible = false
                check(!b.visible && b.opacity === 1 && a.opacity === 0, "hidden cancels transition")
                host.currentPage = "a"
                host.visible = true
                check(a.visible && a.opacity === 1 && !b.visible, "hidden navigation resumes at destination")
                Theme.uiStyle = "classic"
                host.currentPage = "b"
            } else {
                if (b.opacity <= 0) return
                check(b.opacity < 1 && b.scale === 1 && b.transform[0].y === 0 && !wave.active, "classic fade only")
                console.log("MOTION_OK")
                Qt.quit()
            }
            step++
        }
    }
}
