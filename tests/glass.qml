// Run from a temporary copy of shell/ via test_glass.py.
import QtQuick
import Quickshell
import "."

ShellRoot {
    AppLauncher { id: launcher }
    ControlCenter { id: center; appLauncher: launcher }

    function panelFor(item) {
        if (item instanceof GlassSurface && item.visible && item.opacity > 0) return item
        for (const child of item.children) {
            const panel = panelFor(child)
            if (panel) return panel
        }
        return null
    }

    Timer {
        interval: 100
        running: true
        repeat: true
        property int step: 0

        onTriggered: {
            if (Theme.uiStyle !== "glass") return
            const win = step < 2 ? launcher : center
            if (step === 0) {
                launcher.visible = true
                step++
                return
            }
            const panel = panelFor(win.contentItem)
            if (!win.visible || !panel || panel.width <= 0 || panel.height <= 0 ||
                    panel.opacity < 1 || !panel.shaderActive) return
            if (step === 1) {
                launcher.visible = false
                center.openPage("colors")
            } else if (step === 2) {
                if (launcher.visible || center.currentPage !== "colors" || !center.activeLoader.item) return
                center.openSearch("test")
            } else {
                if (center.searchQuery !== "test") return
                center.visible = false
                console.log("GLASS_OVERLAYS_OK")
                Qt.quit()
            }
            step++
        }
    }
}
