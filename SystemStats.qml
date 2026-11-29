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
    property var prevCpuStats: null
    property int sampleCount: 0
    property var cpuHistory: []
    property var ramHistory: []
    readonly property int historyLimit: 60

    // One process for both counters, so the two gauges always agree.
    Process {
        id: statsProc
        command: ["cat", "/proc/stat", "/proc/meminfo"]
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
                // Replace the arrays so graph bindings see the new sample.
                const cpuSeries = root.cpuHistory.slice()
                cpuSeries.push(root.cpuUsage)
                if (cpuSeries.length > root.historyLimit) cpuSeries.shift()
                root.cpuHistory = cpuSeries

                const ramSeries = root.ramHistory.slice()
                ramSeries.push(root.ramUsage)
                if (ramSeries.length > root.historyLimit) ramSeries.shift()
                root.ramHistory = ramSeries

                root.sampleCount++
            }
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: { if (!statsProc.running) statsProc.running = true }
    }
}
