import QtQuick
import Quickshell
import "../shell"

ShellRoot {
    Timer {
        interval: 100
        running: true
        repeat: true
        property int ticks: 0

        onTriggered: {
            if (++ticks > 65) return Qt.quit()
            if (SystemStats.sampleCount < 3) return
            if (SystemStats.cpuHistory.length === SystemStats.sampleCount
                    && SystemStats.ramHistory.length === SystemStats.sampleCount
                    && SystemStats.ramTotalMb > 0 && !SystemStats.tempAvailable
                    && !SystemStats.tempHistory.length) {
                let history = []
                for (let i = 0; i < 62; i++) history = SystemStats.pushHistory(history, i)
                if (history.length === 60 && history[0] === 2 && history[59] === 61)
                    console.log("STATS_OK")
            }
            Qt.quit()
        }
    }
}
