// Run against a temporary copy of shell/ via test_glass.py.
import QtQuick
import Quickshell
import "../shell"
import "../shell/controlcenter"

ShellRoot {
    id: harness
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

    function selectedResult(item) {
        if (item instanceof CCSearchResult && item.selected) return item
        for (const child of item.children) {
            const match = selectedResult(child)
            if (match) return match
        }
        return null
    }

    Timer {
        interval: 100
        running: true
        repeat: true
        property int step: 0

        function fail(reason) {
            console.error("Motion regression:", reason)
            Qt.quit()
        }

        onTriggered: {
            if (step < 6 && Theme.uiStyle !== "glass") return
            const win = step < 2 ? launcher : center
            if (step === 0) {
                const app = { name: "Sample Player", keywords: ["Audio mixer"] }
                if (launcher.scoreApp(app, "mix", false) <= 0 || launcher.scoreApp(app, "absent", false) > 0)
                    return fail("launcher keyword scope")
                if (launcher.evalMath("sqrt(9) + (2 * 4)") !== 11)
                    return fail("launcher expression scope")
                launcher.visible = true
                step++
                return
            }
            const panel = harness.panelFor(win.contentItem)
            if (!win.visible || !panel || panel.width <= 0 || panel.height <= 0 ||
                    panel.opacity < 1 || (step < 7 && !panel.shaderActive)) return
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
                if (center.sections.length !== 11 || center.sectionTabs.map(tab => tab.id).join(",") !== "colors,fonts,studio")
                    return fail("studio navigation")
                if (!center.expanded.colors || center.expanded.power) return
                center.setExpanded("colors", false)
                if (center.expanded.colors || center.currentPage !== "colors") return
                const outgoing = center.activeLoader
                center.moveSidebar(1)
                if (outgoing.enabled || !center.activeLoader.enabled) return fail("page input")
            } else if (step === 3) {
                if (center.currentPage !== "fonts" || center.sectionId !== "colors" || !center.activeLoader.item) return
                if (!center.expanded.colors) return
                const fonts = center.activeLoader.item
                center.navZone = "content"
                const nav = fonts.gridNavigation
                if (nav.count !== FontConfig.availableFonts.length + FontConfig.scalePresets.length + 1)
                    return fail("font count")
                nav.move("down")
                if (center.contentFocusIndex !== nav.rows[0].size) return fail("font rows")
                center.contentFocusIndex = nav.count - 1
                if (fonts.contentY <= 0) return fail("scroll to reset")
                nav.move("up")
                if (center.contentFocusIndex !== nav.rows[nav.rows.length - 2].first)
                    return fail("size row")
                center.activateFocused()
                if (FontConfig.scale !== nav.itemAt(center.contentFocusIndex).modelData) return fail("font size")
                I18n.select("en")
                if (center.activeLoader.item !== fonts) return fail("language reset page")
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
            } else if (step === 6) {
                if (center.searchQuery !== "test" || center.currentEntry.label !== "Обновления") return
                center.openPage("colors")
                center.navZone = "content"
                const colors = center.activeLoader.item
                center.contentFocusIndex = 0
                for (let i = 0; i < colors.gridNavigation.count; ++i) {
                    const target = colors.gridNavigation.itemAt(i)
                    if (!(target instanceof Item) || typeof target.clicked !== "function")
                        return fail("missing color action " + i)
                }
                colors.gridNavigation.move("down")
                if (center.contentFocusIndex !== 3) return fail("motion focus")
                center.activateFocused()
                if (Theme.motionEnabled || Theme.motionLayout || Theme.motionFeedback) return fail("motion toggle")
                colors.gridNavigation.move("down")
                colors.gridNavigation.move("right")
                if (center.contentFocusIndex !== 5) return fail("mode focus")
                colors.gridNavigation.move("down")
                if (center.contentFocusIndex < 6) return fail("preset focus")
                Theme.setUiStyle("classic")
            } else if (step === 7) {
                if (Theme.uiStyle !== "classic" || Theme.motionEnabled) return fail("classic")
                center.openPage("fonts")
                if (center.activeLoader.opacity !== 1) return fail("reduced motion")
                center.loadedPages = ({ fonts: true })
                center.openPage("colors")
                if (!center.activeLoader.item || center.activeLoader.item.cc !== center) return fail("cache reload")
                Theme.setUiStyle("material")
            } else if (step === 8) {
                if (!Theme.materialActive || Theme.motionEnabled) return fail("material")
                Theme.setGlassOpacity(0.61)
                Theme.setGlassOpacity(0.83)
            } else if (step === 10) {
                if (Theme.glassOpacity !== 0.83) return fail("slider")
                FontConfig.setScaleDuringDrag(FontConfig.maxScale)
                center.openSearch("а")
                center.searchCursor = center.searchResults.length - 1
            } else if (step === 12) {
                const row = harness.selectedResult(center.contentItem)
                if (!row || row.title !== center.searchResults[center.searchCursor].label)
                    return fail("search selection")
                let viewport = row.parent
                while (viewport && !(viewport instanceof Flickable)) viewport = viewport.parent
                if (!viewport) return fail("search viewport")
                const top = row.mapToItem(viewport, 0, 0).y
                if (top < -1 || top + row.height > viewport.height + 1)
                    return fail("search scroll")
                row.activated()
                if (center.searchQuery !== "") return fail("search activation")
                for (const page of center.pages) {
                    if (!center.openPage(page.id) || center.activeLoader.pageId !== page.id
                            || !center.activePage || center.activePage.cc !== center)
                        return fail("page registry " + page.id)
                    const nav = center.gridNavigation
                    if (!nav || (page.id !== "display" && nav.count < 1))
                        return fail("missing navigation " + page.id)
                    center.navZone = "content"
                    for (let i = 0; i < nav.count; ++i) {
                        if (!(nav.itemAt(i) instanceof Item) && !nav.listView)
                            return fail("missing target " + page.id + " " + i)
                    }
                    if (page.id === "power") {
                        for (let i = 1; i <= 4; ++i) {
                            center.contentFocusIndex = i
                            center.activateFocused()
                            if (!center.visible) return fail("power hold bypass " + i)
                        }
                    }
                    if (page.id === "widgets") {
                        if (nav.count !== 19) return fail("widget count")
                        for (const index of [2, 5]) {
                            center.contentFocusIndex = index
                            if (!nav.itemAt(index).keyboardFocused) return fail("widget focus " + index)
                            center.activateFocused()
                        }
                        if (WidgetConfig.clockStyle !== "minimal" || WidgetConfig.statsMode !== "minimal")
                            return fail("minimal widget actions")
                    }
                    if (page.id === "dock") {
                        center.contentFocusIndex = 0
                        nav.move("down")
                        if (center.contentFocusIndex !== 1) return fail("dock size focus")
                        nav.move("down")
                        if (center.contentFocusIndex !== 2 || !nav.itemAt(2).keyboardFocused)
                            return fail("dock position focus")
                    }
                }
                center.visible = false
                console.log("GLASS_OVERLAYS_OK")
                Qt.quit()
            }
            step++
        }
    }
}
