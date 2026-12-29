pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

BarService {
    id: root
    readonly property int barCount: 9
    property var bars: Array(barCount).fill(0)
    property var peaks: Array(barCount).fill(0)
    property var smoothed: Array(barCount).fill(0)
    signal frameReady()
    property bool animating: false
    property bool stoppingReader: false
    property string lastFrame: ""

    function resetEnvelope() {
        animating = false
        lastFrame = ""
        bars = Array(barCount).fill(0)
        smoothed = Array(barCount).fill(0)
        peaks = Array(barCount).fill(0)
        frameReady()
    }
    function updateReader() {
        if (!requested) {
            if (cavaProc.running && !stoppingReader) {
                stoppingReader = true
                cavaProc.running = false
            }
            return
        }
        if (!stoppingReader && !cavaProc.running && !writeCfg.running) writeCfg.running = true
    }
    // Moving modules between parents can toggle visibility more than once in
    // one layout pass. Only the final visible/playing state owns the reader.
    onRequestedChanged: Qt.callLater(updateReader)
    Component.onCompleted: Qt.callLater(updateReader)

    // Preserve the original 16 ms attack, release and peak hold during music.
    // Once settled, stop the animation clock; a changed CAVA frame wakes it.
    Timer {
        interval: 16
        running: root.requested && cavaProc.running && root.animating
        repeat: true

        onTriggered: {
            let moving = false, changed = false
            for (let i = 0; i < root.barCount; i++) {
                const target = root.bars[i] / 255, previous = root.smoothed[i], oldPeak = root.peaks[i]
                const delta = target - previous
                // Less than 0.03 logical px at this Canvas height.
                const next = Math.abs(delta) < 1 / 1024 ? target : previous + delta * (delta > 0 ? 0.55 : 0.22)
                const peak = Math.max(next, oldPeak - 0.02)
                root.smoothed[i] = next
                root.peaks[i] = peak
                changed = changed || next !== previous || peak !== oldPeak
                moving = moving || next !== target || peak > next
            }
            if (changed) root.frameReady()
            root.animating = moving
        }
    }

    Process {
        id: writeCfg
        command: ["bash", "-c",
            "mkdir -p /tmp/qs-cava && cat > /tmp/qs-cava/cava.ini <<'CFG'\n" +
            "[general]\n" +
            "framerate = 60\n" +
            "bars = " + root.barCount + "\n" +
            "autosens = 1\n" +
            "sleep_timer = 0\n" +
            "\n" +
            "[input]\n" +
            "method = pipewire\n" +
            "source = auto\n" +
            "\n" +
            "[output]\n" +
            "method = raw\n" +
            "raw_target = /dev/stdout\n" +
            "data_format = ascii\n" +
            "ascii_max_range = 255\n" +
            "bar_delimiter = 59\n" +
            "channels = mono\n" +
            "CFG"
        ]
        running: false
        onExited: (code, status) => { if (code === 0 && root.requested) cavaProc.running = true }
    }

    Process {
        id: cavaProc
        command: ["cava", "-p", "/tmp/qs-cava/cava.ini"]
        running: false

        onExited: {
            const stoppedByUs = root.stoppingReader
            root.stoppingReader = false
            root.resetEnvelope()
            // SIGTERM is asynchronous. A play/show request may already have
            // arrived while the outgoing process still reported running.
            // Never retry an ordinary process failure.
            if (stoppedByUs && root.requested) Qt.callLater(root.updateReader)
        }
        stdout: SplitParser {
            onRead: line => {
                if (!root.requested || line === root.lastFrame) return
                root.lastFrame = line
                const parts = line.split(";")
                if (parts.length < root.barCount) return
                const next = []
                let changed = false
                for (let i = 0; i < root.barCount; i++) {
                    const value = Math.max(0, Math.min(parseInt(parts[i], 10) || 0, 255))
                    next.push(value)
                    changed = changed || value !== root.bars[i]
                }
                if (changed) {
                    root.bars = next
                    root.animating = true
                }
            }
        }
    }
}
