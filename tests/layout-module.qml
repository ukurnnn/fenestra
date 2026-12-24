pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../shell"

ShellRoot {
    Window {
        id: preview
        visible: true
        width: 400
        height: 320
        color: Theme.bg
        Grid {
            id: grid
            anchors.centerIn: parent
            columns: 4
            spacing: 15
            Repeater {
                id: modules
                model: 16
                delegate: LayoutModule {
                    required property int index
                    compact: index >= 8
                    currentLayout: ["EN", "RU", "DEU", "—"][index % 4]
                    connected: index % 4 !== 3
                    hovered: index % 8 >= 4
                    pressed: hovered && connected
                }
            }
        }
        Timer {
            id: cycle
            running: true
            interval: 80
            repeat: false
            property int step: 0
            onTriggered: {
                if (step % 2 === 0) {
                    Theme.sheenEnabled = false
                    Theme.uiStyle = ["glass", "classic", "material"][Math.floor(step / 8)]
                    Theme.matugenColors = step % 8 < 4
                        ? ({bg: "#172027", fg: "#f0f3f5", fgMuted: "#bac3cb", surface: "#26303a", surface1: "#354451", accent: "#9bcfff"})
                        : ({bg: "#fffffa", fg: "#171b20", fgMuted: "#504b50", surface: "#f9f1e7", surface1: "#e5e3dd", accent: "#434b6c"})
                    FontConfig.savedScale = step % 4 === 2 ? 1.5 : 1
                    ++step
                    restart()
                    return
                }
                for (let i=0; i<modules.count; ++i) {
                    const module = modules.itemAt(i)
                    const cap = module.children.find(c => c.objectName === "layoutKeycap")
                    const label = cap.children.find(c => c.objectName === "layoutKeycapText")
                    if (module.width <= 0 || module.height <= 0 || label.width + 0.1 < label.implicitWidth
                        || cap.width <= 0 || cap.x < -0.5 || cap.x + cap.width > module.width + 0.5
                        || label.text !== (module.connected ? module.currentLayout : "—")
                        || ((Math.max(Theme.luminance(label.color), Theme.luminance(cap.color)) + 0.05)
                            / (Math.min(Theme.luminance(label.color), Theme.luminance(cap.color)) + 0.05) < 4.5)) {
                        console.error("LAYOUT_FAIL", i, step, module.width, cap.width, label.width, label.implicitWidth)
                        Qt.quit()
                        return
                    }
                }
                const name = Theme.uiStyle + (step % 8 < 4 ? "-dark-" : "-light-") + Math.round(FontConfig.scale*100)
                grid.grabToImage(result => {
                    if (result.saveToFile(Quickshell.env("HOME") + "/" + name + ".png")) console.log("LAYOUT_FRAME", name)
                    if (++cycle.step === 24) Qt.quit()
                    else cycle.restart()
                })
            }
        }
    }
}
