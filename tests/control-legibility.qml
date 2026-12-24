// A synthetic reading surface; sample actual control ink separately from glyph
// antialiasing and compare it with the rendered fill over both backdrop extremes.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../shell"
import "../shell/controlcenter"

ShellRoot {
    Window {
        visible: true
        width: 464; height: 184
        Rectangle {
            id: card
            anchors.fill: parent
            color: "black"
            GlassSurface {
                anchors.fill: parent
                readingSurface: true
                CCSectionTabs {
                    id: tabs
                    x: 8; y: 8; width: 144; height: 42
                    tabs: [{id:"ru", label:"RU"}, {id:"en", label:"EN"}]
                    current: "ru"
                }
                CCSwitch {
                    id: toggle
                    x: 164; y: 8; width: 196
                    text: I18n.t("Анимации интерфейса", "Interface animations")
                    keyboardFocused: true
                }
                CCTile {
                    id: tile
                    x: 8; y: 82; width: 130; height: 54
                    text: "Focus"; keyboardFocused: true
                }
                CCCornerTile {
                    id: corner
                    x: 152; y: 72; width: 96; height: Math.max(82, implicitHeight)
                    corner: "bottom-right"
                }
            }
            Row {
                x: 0; y: 174
                Rectangle { width: 8; height: 8; color: probe.toggleLabel?.color ?? "red" }
                Rectangle { width: 8; height: 8; color: probe.ru?.color ?? "red" }
                Rectangle { width: 8; height: 8; color: probe.en?.color ?? "red" }
            }
        }
    }

    Timer {
        id: probe
        interval: 25; running: true; repeat: true
        property int step: 0
        property bool armed: false
        property var toggleLabel: null
        property var ru: null
        property var en: null
        readonly property var palettes: [
            {bg:"#1e1e2e", fg:"#cdd6f4", fgMuted:"#a6adc8", surface:"#313244", surface1:"#45475a", accent:"#89b4fa"},
            {bg:"#fafafa", fg:"#20242b", fgMuted:"#535864", surface:"#eeeeee", surface1:"#dddddd", accent:"#193968"},
            {bg:"#707070", fg:"#808080", fgMuted:"#777777", surface:"#767676", surface1:"#787878", accent:"#797979"}
        ]
        function label(parent, text) {
            if (parent instanceof Text && parent.text === text) return parent
            for (const child of parent.children) {
                const nested = label(child, text)
                if (nested) return nested
            }
            return null
        }
        onTriggered: {
            if (Theme.motionEnabled) return
            const style = ["glass", "material", "classic"][Math.floor(step / 12)]
            const palette = Math.floor(step / 4) % 3
            const bright = step % 4 >= 2
            const large = step % 2 !== 0
            if (!armed) {
                Theme.matugenColors = palettes[palette]
                Theme.uiStyle = style
                Theme.glassOpacity = 0.5
                FontConfig.savedScale = large ? 1.5 : 1
                I18n.language = large ? "ru" : "en"
                card.color = bright ? "white" : "black"
                armed = true
                return
            }
            toggleLabel = label(toggle.contentItem, toggle.text)
            const selectedPill = tabs.children.find(c => c.objectName === "cc-section-pill")
            ru = label(selectedPill, "RU"); en = label(tabs, "EN")
            const c = label(corner, corner.label("bottom-right"))
            const name = [style, palette, Number(bright), Number(large)].join("-")
            if (!ru || !en || !c || !toggleLabel) { console.error("Missing control labels"); Qt.quit(); return }
            const rect = c.mapToItem(corner, 0, 0, c.width, c.height)
            const fits = rect.x >= 3 && rect.x + rect.width <= corner.width - 3
                && rect.y >= 0 && rect.y + rect.height <= corner.height && !c.truncated
            console.log("FIT", name, fits, !toggleLabel.truncated)
            running = false
            card.grabToImage(result => {
                if (!result.saveToFile(Quickshell.env("HOME") + "/" + name + ".ppm")) console.error("Save failed", name)
                armed = false
                if (++step === 36) Qt.quit()
                else running = true
            })
        }
    }
}
