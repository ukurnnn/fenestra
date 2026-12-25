// Exercise production GlassSurface with a real Qt Quick RHI in a private Xvfb.
// This tests decoration/motion only; it has no compositor backdrop to refract.
import QtQuick
import Quickshell
import Quickshell.Io
import "../shell"

ShellRoot {
    id: harness

    property var lens: null
    property int frames: 0
    property int changes: 0
    property double lastChange: 0
    property var observations: ({})
    property var normalGeometry: [40, 40, 320, 180]

    FloatingWindow {
        id: window
        title: "Fenestra Glass motion fixture"
        implicitWidth: 640
        implicitHeight: 480
        visible: true
        color: "#465465"

        GlassSurface {
            id: sample
            x: 40; y: 40; width: 320; height: 180
            visible: false
            radius: 24
            sheen: true
        }
    }

    Connections {
        target: window.contentItem.Window.window
        function onFrameSwapped() { ++harness.frames }
    }
    Connections {
        target: harness.lens
        function onSweepChanged() {
            ++harness.changes
            harness.lastChange = Date.now()
        }
    }

    // The test runner has an external deadline. A running Qt Quick Timer is
    // driven by the animation clock, so use a non-rendering wait for quiet
    // intervals instead of accidentally profiling a test-induced frame loop.
    Process {
        id: quietWait
        command: ["/bin/sleep", "0.9"]
        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0) return run.fail("quiet wait failed")
            run.step()
        }
    }

    Timer {
        id: run
        interval: 25
        repeat: true
        running: true
        property int phase: 0
        property double since: Date.now()
        property int startFrames: 0
        property int startChanges: 0
        property real slow: 0
        property real fast: 0

        function next(number) {
            phase = number
            since = Date.now()
            startFrames = harness.frames
            startChanges = harness.changes
            console.log("GLASS_MOTION_PHASE", number, diagnostics())
            if ([2, 5, 7, 11, 14, 17, 20].includes(number)) {
                stop()
                quietWait.running = true
            } else {
                start()
            }
        }
        function diagnostics() {
            return JSON.stringify({phase:phase, elapsed:Date.now()-since,
                style:Theme.renderStyle, motion:Theme.motionEnabled, visible:sample.visible,
                shaderActive:sample.shaderActive, sheenPresented:sample.sheenPresented,
                shaderVisible:harness.lens?.visible ?? false,
                sweep:harness.lens?.sweep ?? null, sweepOpacity:harness.lens?.sweepOpacity ?? null,
                changes:harness.changes-startChanges, submissions:harness.frames-startFrames})
        }
        function fail(reason) {
            stop()
            console.error("GLASS_MOTION_FAILURE", reason, diagnostics())
            Qt.quit()
        }
        function geometry(rect) {
            const actual = [sample.x, sample.y, sample.width, sample.height]
            return actual.every((value, i) => value === rect[i])
                && Math.abs(harness.lens.body.x - rect[2]) < 0.01
                && Math.abs(harness.lens.body.y - rect[3]) < 0.01
        }
        function open(number, speed) {
            Theme.motionSpeed = speed
            next(number)
            sample.visible = true
        }
        function motionEnded(now) {
            return harness.changes - startChanges > 2 && now - harness.lastChange > 220
                && harness.lens.sweep === 1.5 && harness.lens.sweepOpacity === 0
        }
        function motionInProgress() {
            return harness.changes - startChanges >= 2 && harness.lens.sweep > -0.5
                && harness.lens.sweep < 1.5 && harness.lens.sweepOpacity > 0
        }
        function quiet(name) {
            const record = {sweepUpdates: harness.changes - startChanges,
                submissions: harness.frames - startFrames, intervalMs: Date.now() - since}
            harness.observations[name] = record
            if (record.sweepUpdates !== 0 || record.submissions > 2) {
                fail(name + " failed to settle " + JSON.stringify(record))
                return false
            }
            return true
        }

        onTriggered: step()
        function step() {
            const now = Date.now()
            const elapsed = now - since
            if (elapsed > 5000) return fail("phase did not reach expected state")
            if (phase === 0) {
                // The test surface starts hidden. Production shaderActive is
                // deliberately false while hidden; waiting for it here would
                // deadlock before the first opening. Wait for the configured
                // theme and actual host-window submission, not the hidden lens.
                if (!Theme.glassEnabled || harness.frames === 0) return
                harness.lens = sample.children.find(child => child.fragmentShader !== undefined)
                if (!harness.lens) return fail("production shader missing")
                if (sample.shaderActive || harness.lens.visible) return fail("hidden surface retained shader")
                if (!geometry(harness.normalGeometry)) return fail("initial geometry mismatch")
                Theme.motionProfile = "standard"
                Theme.sheenEnabled = true
                open(1, 0.5)
            } else if (phase === 1 || phase === 4) {
                if (!geometry(harness.normalGeometry)) return fail("geometry drift during reveal")
                if (!sample.shaderActive || !harness.lens.visible || !sample.sheenPresented) {
                    if (elapsed > 500) return fail("visible Glass shader did not present")
                    return
                }
                if (!motionEnded(now)) return
                if (harness.frames <= startFrames) return fail("opening submitted no RHI frames")
                const measured = harness.lastChange - since
                if (phase === 1) {
                    slow = measured
                    harness.observations.slowOpeningMs = slow
                    next(2)
                } else {
                    fast = measured
                    harness.observations.fastOpeningMs = fast
                    if (!(slow > 1.65 * fast && fast > 150))
                        return fail("motion speed ignored: slow=" + slow + ", fast=" + fast)
                    next(5)
                }
            } else if (phase === 2 || phase === 5 || phase === 7) {
                if (elapsed < 850) return fail("quiet interval too short")
                if (!quiet(phase === 2 ? "slowSettled" : phase === 5 ? "fastSettled" : "resizeSettled")) return
                if (phase === 2) {
                    sample.visible = false
                    next(3)
                } else if (phase === 5) {
                    // Changing geometry while settled may repaint once, but
                    // must not launch another decorative sweep.
                    sample.width = 380
                    sample.height = 210
                    next(6)
                } else {
                    sample.visible = false
                    sample.width = 320; sample.height = 180
                    next(8)
                }
            } else if (phase === 3) {
                if (elapsed < 150) return
                open(4, 2)
            } else if (phase === 6) {
                if (elapsed < 220) return
                if (!geometry([40, 40, 380, 210])) return fail("resized shader geometry")
                if (harness.changes !== startChanges) return fail("resize restarted sweep")
                next(7)
            } else if (phase === 8) {
                if (elapsed < 120) return
                open(9, 0.5)
            } else if (phase === 9) {
                if (!motionInProgress()) return
                sample.visible = false
                next(10)
            } else if (phase === 10) {
                if (elapsed < 220) return
                if (sample.shaderActive || harness.lens.visible || harness.lens.sweepOpacity !== 0)
                    return fail("hidden surface retained active motion")
                next(11)
            } else if (phase === 11) {
                if (elapsed < 850) return fail("quiet interval too short")
                if (!quiet("hiddenMidSweep")) return
                open(12, 0.5)
            } else if (phase === 12) {
                if (!motionInProgress()) return
                Theme.motionProfile = "reduced"
                next(13)
            } else if (phase === 13) {
                if (elapsed < 220) return
                if (harness.lens.sweepOpacity !== 0) return fail("reduced motion sweep visible")
                next(14)
            } else if (phase === 14) {
                if (elapsed < 850) return fail("quiet interval too short")
                if (!quiet("reducedMidSweep")) return
                sample.visible = false
                next(15)
            } else if (phase === 15) {
                if (elapsed < 120) return
                sample.visible = true
                next(16)
            } else if (phase === 16) {
                if (elapsed < 220) return
                if (harness.lens.sweepOpacity !== 0) return fail("reduced reopen sweep visible")
                next(17)
            } else if (phase === 17) {
                if (elapsed < 850) return fail("quiet interval too short")
                if (!quiet("reducedReopen")) return
                sample.visible = false
                Theme.motionProfile = "standard"
                Theme.sheenEnabled = false
                next(18)
            } else if (phase === 18) {
                if (elapsed < 120) return
                sample.visible = true
                next(19)
            } else if (phase === 19) {
                if (elapsed < 220) return
                if (harness.lens.sweepOpacity !== 0) return fail("master off sweep visible")
                next(20)
            } else if (phase === 20) {
                if (elapsed < 850) return fail("quiet interval too short")
                if (!quiet("masterOffReopen")) return
                Theme.uiStyle = "material"
                next(21)
            } else if (phase === 21) {
                if (elapsed < 200) return
                if (sample.shaderActive) return fail("Material retained Glass shader")
                Theme.uiStyle = "classic"
                next(22)
            } else if (phase === 22) {
                if (elapsed < 200) return
                if (sample.shaderActive) return fail("Classic retained Glass shader")
                if (harness.frames < 4) return fail("no observed RHI frame submissions")
                stop()
                console.log("GLASS_MOTION_OK", JSON.stringify(harness.observations))
                Qt.quit()
            }
        }
    }
}
