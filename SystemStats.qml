pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    width: 0
    height: 0

    property real cpuUsage: 0
    property real ramUsage: 0
    property int ramUsedMb: 0
    property int ramTotalMb: 0
    property real cpuTemp: -1
    readonly property bool tempAvailable: root.cpuTemp >= 0

    property var prevCpuStats: null
    property int sampleCount: 0
    property var cpuHistory: []
    property var ramHistory: []
    property var tempHistory: []
    readonly property int historyLimit: 60

    function pushHistory(list, value) {
        const next = list.slice()
        next.push(value)
        if (next.length > root.historyLimit) next.shift()
        return next
    }

    // One process for CPU, memory and temperature counters, so the gauges
    // agree. The thermal file is optional; cat keeps the other two even when
    // it is missing and stderr is collected only to keep the log clean.
    Process {
        id: statsProc
        command: ["cat", "/proc/stat", "/proc/meminfo", "/sys/class/thermal/thermal_zone0/temp"]
        stderr: StdioCollector {}
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n")
                const parts = lines[0].split(/\s+/).slice(1).map(Number)
                const idle = parts[3] + (parts[4] || 0)
                const total = parts.reduce((a, b) => a + b, 0)
                if (root.prevCpuStats) {
                    const dTotal = total - root.prevCpuStats.total
                    const dIdle = idle - root.prevCpuStats.idle
                    if (dTotal > 0)
                        root.cpuUsage = Math.max(0, Math.min(100, (1 - dIdle / dTotal) * 100))
                }
                root.prevCpuStats = { total: total, idle: idle }

                let memTotal = 0, memAvail = 0
                for (const line of lines) {
                    if (line.startsWith("MemTotal:")) memTotal = parseInt(line.split(/\s+/)[1])
                    else if (line.startsWith("MemAvailable:")) memAvail = parseInt(line.split(/\s+/)[1])
                }
                if (memTotal > 0) {
                    root.ramUsage = Math.max(0, Math.min(100, (memTotal - memAvail) / memTotal * 100))
                    root.ramTotalMb = Math.round(memTotal / 1024)
                    root.ramUsedMb = Math.round((memTotal - memAvail) / 1024)
                }

                // thermal_zone0/temp is a bare millidegree value; /proc files
                // never produce a line that is only digits.
                let celsius = -1
                for (const line of lines) {
                    const token = line.trim()
                    if (/^\d+$/.test(token)) {
                        const value = parseInt(token) / 1000
                        if (value >= 0 && value <= 150) celsius = value
                    }
                }
                if (celsius >= 0) {
                    root.cpuTemp = celsius
                    root.tempHistory = root.pushHistory(root.tempHistory, celsius)
                }

                // Replace the arrays so graph bindings see the new sample.
                root.cpuHistory = root.pushHistory(root.cpuHistory, root.cpuUsage)
                root.ramHistory = root.pushHistory(root.ramHistory, root.ramUsage)
                root.sampleCount++
            }
        }
    }

    // 1 Hz is already a low background rate: one `cat` per second gives the
    // popup a full 60-second history the moment it opens. At 5–10 s the graph
    // would be visibly jagged, so the extra CPU cost is not worth it.
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            if (!statsProc.running) statsProc.running = true
        }
    }
}
