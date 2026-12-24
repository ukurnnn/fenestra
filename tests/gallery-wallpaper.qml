pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../shell"
import "../shell/wallpapers"

ShellRoot {
    id: root
    property string picked: ""
    property string favored: ""
    property string applied: ""
    property int step: 0
    property bool framesPending: false
    readonly property var cases: [
        {style:"material", dark:true, scale:1, width:870, cols:4},
        {style:"glass", dark:true, scale:1, width:630, cols:3},
        {style:"classic", dark:false, scale:1.5, width:420, cols:1},
        {style:"material", dark:false, scale:1.5, width:700, cols:2},
        {style:"material", dark:true, scale:1.5, width:792, height:200, cols:3}
    ]
    function fail(msg) { console.error("GALLERY_FAIL", msg); Qt.quit() }
    function entries() {
        return Array.from({length: 100}, (_, i) => ({
            path: "/synthetic/" + i + ".ppm",
            uri: "file://" + Quickshell.env("HOME") + "/synthetic-" + (i % 8) + ".ppm",
            name: i === 99 ? "Звёздное небо" : ["Blue hour", "Evening haze", "Distant glow", "Moss and mist", "Soft horizon", "Crimson moon", "Quiet waters", "Winter dusk"][i % 8] + " " + (i + 1),
            current: i === 0, favorite: i % 4 === 1
        }))
    }
    Window {
        id: window
        visible: true
        width: 870; height: 510
        color: Theme.bg
        WallpaperGallery {
            id: gallery
            anchors.fill: parent
            items: root.entries()
            selectedPath: "/synthetic/0.ppm"
            onSelectRequested: path => { root.picked = path; selectedPath = path }
            onFavoriteRequested: path => root.favored = path
            onApplyRequested: path => root.applied = path
        }
    }
    Timer {
        id: cycle
        interval: 180
        repeat: true
        running: true
        onTriggered: {
            if (root.framesPending) return
            if (root.step === 0) {
                // Navigation must use identity, including last row, filtered set and busy state.
                if (gallery.visibleCount !== 100 || gallery.favoriteCount !== 25) return root.fail("initial counts")
                if (!gallery.moveSelection("end") || root.picked !== "/synthetic/99.ppm") return root.fail("end")
                if (!gallery.moveSelection(Qt.Key_Home) || root.picked !== "/synthetic/0.ppm") return root.fail("home")
                if (!gallery.moveSelection("down") || root.picked !== "/synthetic/" + gallery.columns + ".ppm") return root.fail("down")
                if (!gallery.toggleSelectedFavorite() || root.favored !== gallery.selectedPath) return root.fail("favorite")
                if (!gallery.activateSelection() || root.applied !== gallery.selectedPath) return root.fail("apply")
                gallery.busy = true
                if (gallery.activateSelection() || gallery.toggleSelectedFavorite()) return root.fail("busy")
                gallery.busy = false
                gallery.query = "ЗВЁЗДНОЕ небо"
                if (gallery.visibleCount !== 1 || !gallery.moveSelection("down") || gallery.selectedPath !== "/synthetic/99.ppm") return root.fail("unicode filter")
                gallery.favoritesOnly = true
                if (gallery.visibleCount !== 0 || gallery.activateSelection() || gallery.moveSelection("home")) return root.fail("empty filter")
                gallery.query = ""
                if (gallery.visibleCount !== 25) return root.fail("favorites")
                gallery.favoritesOnly = false
                gallery.selectedPath = "/synthetic/0.ppm"
                console.log("GALLERY_NAV_OK")
                root.step++
                return
            }
            const index = Math.floor((root.step - 1) / 2)
            if (index >= root.cases.length) {
                console.log("GALLERY_OK"); cycle.stop(); Qt.quit(); return
            }
            const c = root.cases[index]
            if (root.step % 2 === 1) {
                Theme.uiStyle = c.style
                Theme.sheenEnabled = false
                Theme.matugenColors = c.dark
                    ? ({bg:"#152128",fg:"#dce4e7",fgMuted:"#a1b4bb",surface:"#27363f",surface1:"#3a4b56",accent:"#b3dcf4",accent2:"#9eb1e3"})
                    : ({bg:"#faf6ee",fg:"#302a25",fgMuted:"#5d5750",surface:"#f4e9dc",surface1:"#e5d7ca",accent:"#635283",accent2:"#54647b"})
                FontConfig.savedScale = c.scale
                window.width = c.width
                window.height = c.height || 510
                root.step++
                return
            }
            if (gallery.columns !== c.cols) return root.fail("columns " + JSON.stringify(c) + " got " + gallery.columns)
            const grid = gallery.children.find(child => child.objectName === "wallpaperGrid")
            if (!grid || grid.cellHeight > grid.height + .01) return root.fail("first row clipped " + JSON.stringify(c))
            if (c.height && grid.naturalCellHeight <= grid.cellHeight) return root.fail("compact cap not exercised")
            root.framesPending = true
            gallery.grabToImage(result => {
                if (!result.saveToFile(Quickshell.env("HOME") + "/" + c.style + "-" + c.scale + (c.height ? "-compact" : "") + ".png")) return root.fail("save screenshot")
                console.log("GALLERY_FRAME", c.style, c.width, c.scale, gallery.columns, gallery.visibleCount)
                root.step++
                root.framesPending = false
            })
        }
    }
}
