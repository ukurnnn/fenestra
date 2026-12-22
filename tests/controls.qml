// Render only a synthetic test card. No desktop or application pixels.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../shell"
import "../shell/controlcenter"

ShellRoot {
    // Opaque samples decouple contrast checks from glyph antialiasing.
    component InkSamples: Row {
        x: 8
        y: 8
        spacing: 2
        Rectangle { width: 6; height: 6; color: parent.parent.ink }
        Rectangle { width: 6; height: 6; color: parent.parent.detailInk }
    }

    PanelWindow {
        implicitWidth: 568
        implicitHeight: 448
        Rectangle {
            id: card
            anchors.fill: parent
            color: "black"
            Rectangle { y: 224; width: 568; height: 224; color: "white" }
            GlassSurface {
                anchors.fill: parent
                readingSurface: true
                enabled: false
                Repeater {
                    id: tiles
                    model: 6
                    CCTile {
                        required property int index
                        x: 16 + (index % 3) * 184
                        y: 16 + Math.floor(index / 3) * 224
                        width: 168
                        height: 88
                        active: index % 3 === 1
                        keyboardFocused: index % 3 === 0
                        hovered: index % 3 === 2
                        text: I18n.t("Классика", "Classic")
                        subtext: I18n.t("Оформление", "Appearance")
                        icon: "A"
                        InkSamples {}
                    }
                }
                Repeater {
                    id: results
                    model: 6
                    CCSearchResult {
                        required property int index
                        x: 16 + (index % 3) * 184
                        y: 112 + Math.floor(index / 3) * 224
                        width: 168
                        selected: index % 3 === 1
                        hovered: index % 3 === 2
                        title: I18n.t("Анимации интерфейса", "Interface animations")
                        detail: I18n.t("Тема  ›  Цвета", "Theme  ›  Colors")
                        InkSamples {}
                    }
                }
            }
        }
    }

    // Sample actual animated fills and both inks, independent of glyph rasterization.
    FrameAnimation {
        id: transition
        running: false
        onTriggered: {
            const tile = tiles.itemAt(0)
            console.log("FRAME", tile.color.toString(), tile.ink.toString(), tile.detailInk.toString())
        }
    }

    Timer {
        id: finish
        interval: 800
        onTriggered: Qt.quit()
    }

    Timer {
        id: cycle
        interval: 60
        running: true
        repeat: true
        property int step: 0
        readonly property var styles: ["glass", "material", "classic"]
        function fits(item) {
            const column = item.children.find(child => child instanceof Column)
            return column && column.height <= item.height
                && !column.children.some(c => c.visible && c.truncated)
        }
        onTriggered: {
            if (step === 0 && Theme.motionEnabled) return
            if (step % 2 === 0) {
                Theme.uiStyle = styles[Math.floor(step / 16) % styles.length]
                Theme.glassOpacity = step % 16 >= 8 ? 0.5 : 0.75
                if (step === 48)
                    Theme.matugenColors = ({ bg: "#fafafa", fg: "#20242b", fgMuted: "#535864",
                                             surface: "#eeeeee", surface1: "#dddddd", accent: "#193968" })
                if (step === 96) {
                    FontConfig.savedFamily = "FiraCode Nerd Font"
                    Theme.matugenColors = ({ bg: "#707070", fg: "#808080", fgMuted: "#777777",
                                             surface: "#767676", surface1: "#787878", accent: "#797979" })
                }
                FontConfig.savedScale = step % 8 >= 4 ? FontConfig.maxScale : 1
                I18n.language = step % 4 ? "en" : "ru"
                step++
                return
            }
            running = false
            const name = Theme.uiStyle + "-" + I18n.language + (step >= 96 ? "-custom" : step >= 48 ? "-light" : "-dark")
                + "-" + Math.round(100 * Theme.glassOpacity) + "-" + Math.round(100 * FontConfig.scale)
            for (let i = 0; i < tiles.count; ++i) {
                const result = results.itemAt(i)
                if (!fits(tiles.itemAt(i)) || !fits(result) || result.height > 112) {
                    console.error("Clipped control", name, i)
                    Qt.quit()
                    return
                }
            }
            card.grabToImage(result => {
                if (result.saveToFile(Quickshell.env("HOME") + "/" + name + ".ppm"))
                    console.log("CARD_OK", name)
                if (++cycle.step === 144) {
                    Theme.sheenEnabled = true
                    Theme.matugenColors = ({ bg: "#fafafa", fg: "#222222", fgMuted: "#333333",
                                             surface: "#ffffff", surface1: "#eeeeee", accent: "#193968" })
                    transition.start()
                    finish.start()
                } else cycle.running = true
            })
        }
    }
}
