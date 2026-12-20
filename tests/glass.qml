// Run from a temporary copy of shell/ via test_glass.py.
import QtQuick
import Quickshell
import "."

ShellRoot {
    AppLauncher {
        id: launcher
        // Grab only this test item, never the desktop or application content.
        Rectangle {
            id: swatch
            width: 384
            height: 224
            color: "#808080"
            Rectangle { x: 0; y: 80; width: 192; height: 64; color: "black" }
            Rectangle { x: 192; y: 80; width: 192; height: 64; color: "white" }
            GlassSurface {
                id: sample
                anchors.fill: parent
                anchors.margins: 24
                enabled: false
            }
        }
    }
    ControlCenter { id: center; appLauncher: launcher }

    function panelFor(item) {
        if (item !== sample && item instanceof GlassSurface && item.visible && item.opacity > 0) return item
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
                if (!sample.shaderActive) return
                running = false
                swatch.grabToImage(result => {
                    if (result.saveToFile(Quickshell.env("PANEL_IMAGE"))) console.log("PANEL_IMAGE_OK")
                    launcher.visible = false
                    center.openPage("colors")
                    running = true
                })
            } else if (step === 2) {
                if (launcher.visible || center.currentPage !== "colors" || !center.activeLoader.item) return
                if (center.sections.length !== 10 || center.sectionTabs.length !== 2) return
                if (!center.expanded.colors || center.expanded.power) return
                center.setExpanded("colors", false)
                if (center.expanded.colors || center.currentPage !== "colors") return
                center.moveSidebar(1)
            } else if (step === 3) {
                if (center.currentPage !== "fonts" || center.sectionId !== "colors" || !center.activeLoader.item) return
                if (!center.expanded.colors) return
                I18n.select("en")
                center.openPage("power")
            } else if (step === 4) {
                if (center.currentPage !== "power" || center.sectionTabs.length !== 2) return
                if (!center.expanded.colors || !center.expanded.power || center.currentEntry.label !== "Power") return
                center.setExpanded("power", false)
                center.openSearch("updates")
                if (!center.searchResults.length) return
                center.gotoSearchResult(center.searchResults[0].page)
            } else if (step === 5) {
                if (center.currentPage !== "updates" || center.sectionId !== "power" ||
                        !center.activeLoader.item || center.searchQuery !== "") return
                if (!center.expanded.power || center.currentEntry.label !== "Updates") return
                I18n.select("ru")
                center.openSearch("test")
            } else {
                if (center.searchQuery !== "test" || center.currentEntry.label !== "Обновления") return
                center.visible = false
                console.log("GLASS_OVERLAYS_OK")
                Qt.quit()
            }
            step++
        }
    }
}
