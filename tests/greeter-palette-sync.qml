import QtQuick
import Quickshell
import Quickshell.Io
import "../shell"

ShellRoot {
    id: root
    property int step: 0
    property int ticks: 0
    property int previewTicks: 0
    GreeterPaletteSync { allowExport: true }
    FileView {
        id: paletteFile
        path: Theme.matugenColorsPath
        preload: true
        atomicWrites: true
    }
    FileView {
        id: snapshot
        path: Theme.configHome + "/shared-root/shared/matugen-colors.json"
        preload: true
        printErrors: false
    }
    Timer {
        interval: 100
        repeat: true
        running: true
        onTriggered: {
            if (++root.ticks > 80) {
                console.error("GREETER_SYNC_FAIL timeout", root.step)
                Qt.quit()
                return
            }
            snapshot.reload()
            let colors
            try { colors = JSON.parse(snapshot.text()) } catch (_) { return }
            if (root.step === 0 && Theme.primaryColorsLoaded && colors.bg === "#1e1e2e") {
                Theme.studioDraft = {preset: {palette: Object.assign({}, Theme.matugenColors, {bg: "#123456"})}}
                root.step = 1
            } else if (root.step === 1) {
                if (colors.bg !== "#1e1e2e") {
                    console.error("GREETER_SYNC_FAIL preview leaked", colors.bg)
                    Qt.quit()
                    return
                }
                if (++root.previewTicks < 6) return
                Theme.studioDraft = null
                paletteFile.setText(JSON.stringify(Object.assign({}, Theme.matugenColors, {bg: "#090a0b"})))
                root.step = 2
            } else if (root.step === 2 && colors.bg === "#090a0b") {
                console.log("GREETER_SYNC_COMMITTED")
                Qt.quit()
            }
        }
    }
}
