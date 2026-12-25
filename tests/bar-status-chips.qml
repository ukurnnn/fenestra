pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../shell"

ShellRoot {
    Window {
        id: preview
        visible: true
        width: 900
        height: 140
        color: Theme.bg
        Row {
            id: row
            anchors.centerIn: parent
            spacing: Math.round(4 * FontConfig.scale)
            BarStatusChip { id: mic; icon: "󰍬"; text: "9%"; reserveText: "100%"; tone: Theme.green }
            BarStatusChip { id: volume; icon: "󰕾"; text: "80%"; reserveText: "100%"; tone: Theme.accent }
            BarStatusChip { id: cpu; icon: "󰍛"; text: "23%"; reserveText: "100%"; tone: Theme.accent }
            BarStatusChip { id: ram; icon: "󰘚"; text: "99%"; reserveText: "100%"; tone: Theme.red }
            LayoutModule { currentLayout: "EN"; connected: true }
            BarStatusChip { id: network; icon: "󰤨"; text: "Long network name · 012345678901234567890123456789"; tone: Theme.green }
            BarStatusChip { id: updates; icon: "󰚰"; tone: Theme.fgMuted }
        }
        Timer {
            id: cycle
            running: true
            interval: 100
            repeat: false
            property int step: 0
            property real previousWidth: 0
            function ratio(a, b) { const l1 = Theme.luminance(a), l2 = Theme.luminance(b); return (Math.max(l1, l2)+.05)/(Math.min(l1,l2)+.05) }
            function inspect(chip) {
                const fill = chip.children.find(c => c.objectName === "statusChipSurface")
                const badge = chip.children.find(c => c.objectName === "statusChipBadge")
                const label = chip.children.find(c => c.objectName === "statusChipLabel")
                const glyph = badge.children.find(c => c.objectName === "statusChipIcon")
                // Nested glass controls must not be opaque slabs. Test the
                // actual composited label backing on both extreme backdrops,
                // using the same contrast-bounded outer material as the bar.
                if (Theme.glassEnabled) {
                    const barFace = Theme.glassChromeBacking(Theme.barSurfaceTint(Theme.glassIsland), false)
                    if (!Theme.glassManual && fill.color.a >= 0.6) return false
                    if (Theme.glassManual && Math.abs(barFace.a - Theme.glassManualCoverage) > 0.006) return false
                    if (label.visible) {
                        const backs = ["#000000", "#ffffff"].map(bg => Qt.tint(Qt.tint(bg, barFace), fill.color))
                        const level = Theme.luminance(label.color)
                        const limits = backs.map(bg => Theme.luminance(bg))
                        if (backs.some(bg => ratio(label.color, bg) < 4.5)
                            || (level > Math.min(...limits) && level < Math.max(...limits))) return false
                    }
                } else if (fill.color.a !== 1) return false
                return chip.width > 0 && chip.height === Math.round(22 * FontConfig.scale)
                    && badge.width <= chip.width && glyph.width <= badge.width && glyph.height <= badge.height
                    && ratio(glyph.color, badge.color) >= 4.5
                    && (!label.visible || (label.x + label.width <= chip.width + .1 && ratio(label.color, fill.color) >= 4.5))
            }
            onTriggered: {
                if (step % 3 === 0) {
                    const c = Math.floor(step / 3)
                    Theme.sheenEnabled = false
                    const manual = c >= 12
                    Theme.uiStyle = manual ? "glass" : ["glass", "classic", "material"][Math.floor(c / 4)]
                    Theme.glassAdaptive = !manual
                    Theme.glassOpacity = manual ? (c >= 16 ? 0.55 : 0.5) : 0.75
                    mic.hovered = manual && c % 2 === 0
                    mic.pressed = manual && c % 2 === 1
                    Theme.matugenColors = c % 4 < 2
                        ? ({bg: "#172027", fg: "#f0f3f5", fgMuted: "#bac3cb", surface: "#26303a", surface1: "#354451", accent: "#9bcfff"})
                        : ({bg: "#fffffa", fg: "#171b20", fgMuted: "#504b50", surface: "#f9f1e7", surface1: "#e5e3dd", accent: "#434b6c"})
                    FontConfig.savedScale = c % 2 === 0 ? 1 : 1.5
                    mic.text = "9%"; mic.icon = "󰍬"; mic.tone = Theme.green
                    ++step; restart(); return
                }
                if (step % 3 === 1) {
                    previousWidth = mic.width
                    mic.text = "100%"; mic.icon = "󰍭"; mic.tone = Theme.red
                    ++step; restart(); return
                }
                if (Math.abs(mic.width - previousWidth) > .1 || ![mic,volume,cpu,ram,network,updates].every(inspect)
                    || row.width > preview.width || network.children.find(c => c.objectName === "statusChipLabel").width > network.maximumLabelWidth + .1) {
                    console.error("STATUS_CHIP_FAIL", step, mic.width, previousWidth, row.width)
                    Qt.quit(); return
                }
                const c = Math.floor(step / 3)
                const family = c < 12 ? Theme.uiStyle : (c < 16 ? "glassmanual10" : "glassmanual19")
                const name = family + (c % 4 < 2 ? "-dark-" : "-light-") + Math.round(FontConfig.scale*100)
                row.grabToImage(result => {
                    if (result.saveToFile(Quickshell.env("HOME") + "/" + name + ".png")) console.log("STATUS_CHIP_FRAME", name)
                    if (++cycle.step === 60) Qt.quit(); else cycle.restart()
                })
            }
        }
    }
}
