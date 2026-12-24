import QtQuick
import Quickshell
import Quickshell.Io
import "../shell"

ShellRoot {
    id: root
    property int step: 0
    property int ticks: 0
    ControlCenter { id: center }
    FileView {
        id: paletteFile
        path: Theme.matugenColorsPath
        preload: true
        watchChanges: false
        atomicWrites: true
        printErrors: false
    }
    FileView {
        id: kittyColors
        path: Theme.configHome + "/kitty/fenestra-colors.conf"
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    Timer {
        interval: 100
        repeat: true
        running: true
        onTriggered: {
            if (++root.ticks > 180) {
                console.error("APP_THEME_FAIL timeout", root.step, center.activePage?.error, center.activePage?.note)
                Qt.quit()
                return
            }
            const page = center.activePage
            if (root.step === 0 && Theme.primaryColorsLoaded) {
                center.visible = true
                center.openPage("appthemes")
                root.step = 1
            } else if (root.step === 1 && page?.entries?.length === 6 && !page.busy) {
                const target = page.entries.findIndex(x => x.id === "kitty")
                if (target < 0 || !page.entries[target].detected || page.entries[target].managed) {
                    console.error("APP_THEME_FAIL discovery")
                    Qt.quit()
                    return
                }
                center.navZone = "content"
                center.contentFocusIndex = target + 1
                center.activateFocused()
                root.step = 2
            } else if (root.step === 2 && page?.proposal && !page.busy) {
                if (page.proposal.target !== "kitty" || page.proposal.operations.length !== 2) {
                    console.error("APP_THEME_FAIL preview")
                    Qt.quit()
                    return
                }
                center.contentFocusIndex = page.entries.length + 1
                center.activateFocused()
                root.step = 3
            } else if (root.step === 3 && !page?.busy && page?.entries?.find(x => x.id === "kitty")?.managed) {
                kittyColors.reload()
                if (!kittyColors.text().includes("background #1e1e2e")) return
                console.log("APP_THEME_APPLIED")
                const next = Object.assign({}, Theme.matugenColors, { bg: "#090a0b" })
                paletteFile.setText(JSON.stringify(next))
                root.step = 4
            } else if (root.step === 4) {
                kittyColors.reload()
                if (!kittyColors.text().includes("background #090a0b")) return
                console.log("APP_THEME_FOLLOWED")
                center.navZone = "content"
                center.contentFocusIndex = page.entries.findIndex(x => x.id === "kitty") + 1
                center.activateFocused()
                root.step = 5
            } else if (root.step === 5 && !page?.busy && page?.entries?.find(x => x.id === "kitty")?.managed === false) {
                console.log("APP_THEME_ROLLED_BACK")
                Qt.quit()
            }
        }
    }
}
