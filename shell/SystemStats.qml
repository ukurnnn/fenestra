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

    // Keep the 60-second history warm without spawning a process every second.
    // Wait for all three asynchronous reads, including a missing thermal sensor.
    property int pending: 3
    property string cpuData: ""
    property string memoryData: ""
    property string thermalData: ""

    FileView {
        id: cpu
        path: "/proc/stat"
        preload: true
        onLoaded: { root.cpuData = text().split("\n", 1)[0]; root.completeRead() }
        onLoadFailed: { root.cpuData = ""; root.completeRead() }
    }
    FileView {
        id: memory
        path: "/proc/meminfo"
        preload: true
        onLoaded: { root.memoryData = text(); root.completeRead() }
        onLoadFailed: { root.memoryData = ""; root.completeRead() }
    }
    FileView {
        id: thermal
        path: "/sys/class/thermal/thermal_zone0/temp"
        preload: true
        printErrors: false
        onLoaded: { root.thermalData = text().trim(); root.completeRead() }
        onLoadFailed: { root.thermalData = ""; root.completeRead() }
    }

    function completeRead() {
        if (--pending !== 0) return
        // Linux already includes guest and guest_nice in user and nice.
        const parts = cpuData.trim().split(/\s+/).slice(1, 9).map(Number)
        if (parts.length >= 4 && parts.every(Number.isFinite)) {
            const idle = parts[3] + (parts[4] || 0)
            const total = parts.reduce((a, b) => a + b, 0)
            if (prevCpuStats && total > prevCpuStats.total) {
                const busy = 1 - (idle - prevCpuStats.idle) / (total - prevCpuStats.total)
                cpuUsage = Math.max(0, Math.min(100, busy * 100))
            }
            prevCpuStats = { total, idle }
            cpuHistory = pushHistory(cpuHistory, cpuUsage)
        }

        const memTotal = Number(memoryData.match(/^MemTotal:\s+(\d+)/m)?.[1])
        const memAvail = Number(memoryData.match(/^MemAvailable:\s+(\d+)/m)?.[1])
        if (memTotal > 0 && memAvail >= 0 && memAvail <= memTotal) {
            ramUsage = (memTotal - memAvail) / memTotal * 100
            ramTotalMb = Math.round(memTotal / 1024)
            ramUsedMb = Math.round((memTotal - memAvail) / 1024)
            ramHistory = pushHistory(ramHistory, ramUsage)
        }

        const temp = parseInt(thermalData, 10) / 1000
        cpuTemp = temp >= 0 && temp <= 150 ? temp : -1
        if (tempAvailable) tempHistory = pushHistory(tempHistory, cpuTemp)
        sampleCount++
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            if (root.pending !== 0) return
            root.pending = 3
            cpu.reload()
            memory.reload()
            thermal.reload()
        }
    }
}
