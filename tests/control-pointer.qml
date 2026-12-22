// A real Qt window rendered offscreen. Inject only synthetic QtTest events.
pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import "../shell"
import "../shell/controlcenter"

ShellRoot {
    Window {
        id: window
        width: 350; height: 150; visible: true
        CCTile {
            id: tile
            x: 30; y: 30; width: 140; height: 60
            property int clicks: 0
            text: "Test"
            onClicked: ++clicks
        }
        CCSwitch { id: toggle; x: 185; y: 30; width: 140; height: 60; text: "Test" }
    }
    TestEvent { id: pointer }
    Timer {
        property int step: 0
        interval: 170
        running: true
        repeat: true
        function check(ok, label) {
            if (!ok) { console.error("POINTER_FAIL", step, label); Qt.quit() }
        }
        onTriggered: {
            switch (step++) {
            case 0:
                pointer.mousePress(tile, 1, 25, Qt.LeftButton, Qt.NoModifier, 0)
                check(tile.down, "press at left edge")
                break
            case 1:
                // window coordinates are held steady, not mapped into a scaled tile.
                pointer.mouseRelease(window.contentItem, 31, 55, Qt.LeftButton, Qt.NoModifier, 0)
                check(tile.clicks === 1 && !tile.down, "release at original edge")
                pointer.mousePress(tile, 60, 25, Qt.LeftButton, Qt.NoModifier, 0)
                pointer.mouseMove(window.contentItem, 10, 55, 0, Qt.LeftButton, Qt.NoModifier)
                pointer.mouseRelease(window.contentItem, 10, 55, Qt.LeftButton, Qt.NoModifier, 0)
                check(tile.clicks === 1 && !tile.down, "drag outside cancels")
                pointer.mouseClick(toggle, toggle.width - 22, 30, Qt.LeftButton, Qt.NoModifier, 0)
                check(toggle.checked, "switch clickable")
                break
            case 2:
                window.visible = false
                check(!tile.motion && !toggle.motion, "unmapped controls pause")
                console.log("POINTER_OK")
                Qt.quit()
            }
        }
    }
}
