// Render only a synthetic test card. No desktop or application pixels.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "."

ShellRoot {
    PanelWindow {
        implicitWidth: 384
        implicitHeight: 208
        Rectangle {
            id: card
            anchors.fill: parent
            color: "black"
            Rectangle { y: 104; width: 384; height: 104; color: "white" }
            GlassSurface {
                anchors.fill: parent
                readingSurface: true
                enabled: false
                Repeater {
                    id: tiles
                    model: 4
                    CCTile {
                        id: tile
                        required property int index
                        x: 16 + (index % 2) * 184
                        y: 16 + Math.floor(index / 2) * 104
                        width: 168
                        height: 72
                        active: index % 2 === 1
                        keyboardFocused: !active
                        text: I18n.t("Классика", "Classic")
                        icon: "A"
                        // Solid text-color sample, independent of font antialiasing.
                        Rectangle { x: 10; y: 32; width: 8; height: 8; color: tile.ink }
                    }
                }
            }
        }
    }

    Timer {
        id: cycle
        interval: 100
        running: true
        repeat: true
        property int step: 0
        readonly property var styles: ["glass", "material", "classic"]
        onTriggered: {
            if (step === 0 && Theme.motionEnabled) return
            if (step % 2 === 0) {
                Theme.uiStyle = styles[Math.floor(step / 8) % styles.length]
                Theme.glassOpacity = step % 8 >= 4 ? 0.5 : 0.75
                if (step === 24)
                    Theme.matugenColors = ({ bg: "#fafafa", fg: "#20242b", surface: "#eeeeee",
                                             surface1: "#dddddd", accent: "#193968" })
                FontConfig.scale = step % 4 ? FontConfig.maxScale : 1
                I18n.language = step % 4 ? "en" : "ru"
                step++
                return
            }
            running = false
            for (let i = 0; i < tiles.count; ++i) {
                const tile = tiles.itemAt(i)
                const column = tile.children.find(child => child instanceof Column)
                if (!column || column.height > tile.height || column.children.some(c => c.visible && c.truncated)) {
                    console.error("Tile content clipped", i, Theme.uiStyle, I18n.language, FontConfig.scale)
                    Qt.quit()
                    return
                }
            }
            const name = Theme.uiStyle + "-" + I18n.language + (step >= 24 ? "-light" : "-dark")
                + "-" + Math.round(100 * Theme.glassOpacity)
            card.grabToImage(result => {
                if (result.saveToFile(Quickshell.env("HOME") + "/" + name + ".ppm"))
                    console.log("CARD_OK", name)
                if (++cycle.step === 48) Qt.quit()
                else cycle.running = true
            })
        }
    }
}
