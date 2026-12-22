// Run in a temporary copy of shell/ on an isolated Wayland output.
// frameSwapped measures Qt submissions, not physical presentation times.
import QtQuick
import Quickshell
import "../shell"

ShellRoot {
    ControlCenter {
        id: center
        property int frames: 0
        property var gaps: []
        property double last: 0

        Connections {
            target: center.contentItem.Window.window
            function onFrameSwapped() {
                const now = Date.now()
                center.frames++
                if (center.last > 0) center.gaps.push(now - center.last)
                center.last = now
            }
        }
    }

    Timer {
        readonly property bool shortRun: Quickshell.env("FENESTRA_SHORT_BENCHMARK") === "1"
        readonly property int firstSwitch: shortRun ? 8 : 34
        readonly property int lastSwitch: firstSwitch + (shortRun ? 6 : 30)
        interval: 500
        running: true
        repeat: true
        property int step: 0
        onTriggered: {
            if (step === 0) {
                center.openPage("colors")
            } else if (step === 4 || step === firstSwitch) {
                if (step === 4 && shortRun && (Theme.uiStyle !== Quickshell.env("FENESTRA_EXPECT_STYLE")
                    || Math.abs(FontConfig.scale - Number(Quickshell.env("FENESTRA_EXPECT_SCALE"))) > 0.001)) {
                    console.error("MEASURE config mismatch", Theme.uiStyle, FontConfig.scale)
                    Qt.quit()
                    return
                }
                if (step === firstSwitch) console.log("MEASURE idle", center.frames)
                center.frames = 0
                center.last = 0
                center.gaps = []
                console.log("MEASURE", step === 4 ? "start" : "switch")
            }
            if (step >= firstSwitch && step < lastSwitch) {
                // Exclude the quiet time between two independent transitions.
                center.last = 0
                center.openPage(step % 2 ? "colors" : "fonts")
            }
            if (step === lastSwitch) {
                const gaps = center.gaps.sort((a, b) => a - b)
                const p95 = gaps.length ? gaps[Math.floor(0.95 * gaps.length)] : "n/a"
                console.log("MEASURE end", center.frames, p95)
                Qt.quit()
            }
            step++
        }
    }
}
