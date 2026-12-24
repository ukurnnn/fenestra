pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../shell"
import "../shell/controlcenter"

ShellRoot {
    Window {
        visible: true
        width: 640
        height: 640
        color: Theme.bg
        CCBarPage {
            id: page
            cc: QtObject {
                property string navZone: "sidebar"
                property string currentPage: "bar"
                property int contentFocusIndex: 0
                property Item activePage: page
            }
        }
    }

    Timer {
        id: cycle
        interval: 60
        running: true
        property int step: 0
        readonly property var styles: ["glass", "material", "classic"]
        function glyph(node) {
            if (node instanceof CCScreenEdgeIcon) return node
            for (const child of node.children) {
                const found = glyph(child)
                if (found) return found
            }
            return null
        }
        onTriggered: {
            const grid = page.gridNavigation.groups.find(group => group?.objectName === "bar-position-grid")
            if (step % 2 === 0) {
                Theme.sheenEnabled = false
                Theme.uiStyle = styles[Math.floor(step / 4) % styles.length]
                Theme.matugenColors = step < 12
                    ? ({bg: "#172027", fg: "#f0f3f5", fgMuted: "#bac3cb", surface: "#26303a", surface1: "#354451", accent: "#9bcfff"})
                    : ({bg: "#fffffa", fg: "#171b20", fgMuted: "#504b50", surface: "#f9f1e7", surface1: "#e5e3dd", accent: "#434b6c"})
                FontConfig.savedScale = step % 4 === 2 ? 1.5 : 1
                // Exercise both selected and unselected fills.
                BarConfig.position = ["top", "bottom", "left", "right"][Math.floor(step / 2) % 4]
                ++step
                restart()
                return
            }
            const frames = []
            for (let i = 0; i < grid.count; ++i) {
                const tile = grid.itemAt(i)
                const icon = glyph(tile)
                if (!icon || !icon.visible || icon.edge !== tile.modelData.id
                        || icon.width !== Math.round(24 * FontConfig.scale)
                        || icon.height !== Math.round(18 * FontConfig.scale)
                        || tile.active !== (icon.edge === BarConfig.position)) {
                    console.error("EDGE_ICON_FAIL", i)
                    Qt.quit()
                    return
                }
                const pos = icon.mapToItem(grid, 0, 0)
                frames.push([icon.edge, Math.round(pos.x), Math.round(pos.y), icon.width, icon.height])
            }
            const name = Theme.uiStyle + (step < 12 ? "-dark-" : "-light-") + Math.round(FontConfig.scale * 100)
            grid.grabToImage(result => {
                if (result.saveToFile(Quickshell.env("HOME") + "/" + name + ".ppm"))
                    console.log("EDGE_FRAME", name, JSON.stringify(frames))
                if (++cycle.step === 24) Qt.quit()
                else cycle.restart()
            })
        }
    }
}
