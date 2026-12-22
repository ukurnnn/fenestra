import QtQuick
import Quickshell
import Quickshell.Io
import "../shell"

ShellRoot {
    FileView { id: external; path: Theme.uiStylePath; atomicWrites: true; blockWrites: true; printErrors: false }
    Timer {
        id: probe
        interval: 25; running: true; repeat: true
        property int step: 0
        property double started: 0
        function fault(label) { stop(); console.error("SLIDER_FAIL", label); Qt.quit() }
        onTriggered: {
            const f = Theme.qaStyleFile
            if (step === 0) {
                if (Theme.uiStyle !== "material") return
                Theme.setUiStyle("glass")
                f.waitForJob()
                Theme.setGlassOpacity(0.61)
                Theme.setGlassOpacity(0.83)
                // The exact reload issued by onFileChanged, deliberately
                // completed inside the 120 ms slider persistence window.
                f.reload(); f.waitForJob()
                if (Theme.glassOpacity !== 0.83) return fault("own save erased drag: " + Theme.glassOpacity)
                started = Date.now(); step++
            } else if (Date.now() - started > 240) {
                f.reload(); f.waitForJob()
                const obj = JSON.parse(f.text())
                if (obj.glassOpacity !== 0.83 || obj.uiStyle !== "glass") return fault("drag not saved")
                // This is a genuine external edit, not an echo. Even while a
                // second drag is pending, the normal reload path must work.
                Theme.setGlassOpacity(0.9)
                obj.glassOpacity = 0.68; obj.uiStyle = "classic"
                external.setText(JSON.stringify(obj)); external.waitForJob()
                f.reload(); f.waitForJob()
                if (Theme.glassOpacity !== 0.68 || Theme.uiStyle !== "classic") return fault("external edit ignored")
                stop(); console.log("SLIDER_OK"); Qt.quit()
            }
        }
    }
}
