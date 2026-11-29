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
    property real netRxBps: 0
    property real netTxBps: 0
    property real netRxPct: 0
    property real netTxPct: 0
    property real tempC: -1
    property real tempPct: 0

    property var prevCpuStats: null
    property var prevNetStats: null
    property int sampleCount: 0
    property var cpuHistory: []
    property var ramHistory: []
    property var netRxHistory: []
    property var netTxHistory: []
    property var tempHistory: []
    readonly property int historyLimit: 60

    function pushHistory(list, value) {
        const next = list.slice()
        next.push(value)
        if (next.length > root.historyLimit) next.shift()
        return next
    }

    // One process for CPU, memory and network counters, so the gauges agree.
    Process {
        id: statsProc
        command: ["cat", "/proc/stat", "/proc/meminfo", "/proc/net/dev"]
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

                let rx = 0, tx = 0
                for (const line of lines) {
                    const m = line.match(/^\s*([^:]+):\s*(.*)$/)
                    if (!m || m[1].trim() === "lo") continue
                    const fields = m[2].split(/\s+/).map(Number)
                    rx += fields[0] || 0
                    tx += fields[8] || 0
                }
                const now = Date.now()
                if (root.prevNetStats) {
                    const dt = Math.max(0.2, (now - root.prevNetStats.time) / 1000)
                    root.netRxBps = Math.max(0, (rx - root.prevNetStats.rx) / dt)
                    root.netTxBps = Math.max(0, (tx - root.prevNetStats.tx) / dt)
                }
                root.prevNetStats = { rx: rx, tx: tx, time: now }
                root.netRxPct = Math.min(100, root.netRxBps / (10 * 1024 * 1024) * 100)
                root.netTxPct = Math.min(100, root.netTxBps / (10 * 1024 * 1024) * 100)

                // Replace the arrays so graph bindings see the new sample.
                root.cpuHistory = root.pushHistory(root.cpuHistory, root.cpuUsage)
                root.ramHistory = root.pushHistory(root.ramHistory, root.ramUsage)
                root.netRxHistory = root.pushHistory(root.netRxHistory, root.netRxPct)
                root.netTxHistory = root.pushHistory(root.netTxHistory, root.netTxPct)
                root.sampleCount++
            }
        }
    }

    Process {
        id: tempProc
        command: ["bash", "-lc", "cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                let hottest = -1
                for (const line of this.text.split("\n")) {
                    const millideg = parseInt(line.trim(), 10)
                    if (isFinite(millideg) && millideg > 0) hottest = Math.max(hottest, millideg / 1000)
                }
                root.tempC = hottest
                root.tempPct = hottest < 0 ? 0 : Math.max(0, Math.min(100, hottest))
                root.tempHistory = root.pushHistory(root.tempHistory, root.tempPct)
            }
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            if (!statsProc.running) statsProc.running = true
            if (!tempProc.running) tempProc.running = true
        }
    }
}
