pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../shell"
import "../shell/widgets" as Parts

// Render the production plate, not a reconstruction, on opposite backdrops.
ShellRoot {
    Window {
        id: preview
        visible: true
        width: 440
        height: 190
        color: "black"

        Row {
            id: samples
            anchors.centerIn: parent
            Repeater {
                model: ["#000000", "#ffffff"]
                delegate: Rectangle {
                    required property string modelData
                    id: swatch
                    width: 220
                    height: 190
                    color: modelData
                    Parts.WidgetPlate {
                        id: plate
                        objectName: "glassPlate"
                        anchors.centerIn: parent
                        width: 200
                        height: 170
                        Text {
                            anchors.centerIn: parent
                            text: "12:45"
                            font.pixelSize: 24
                            color: Theme.readableInk(Theme.fg, plate.inkReference)
                        }
                    }
                }
            }
        }
        Timer {
            id: sequence
            running: true
            interval: 180
            repeat: false
            property int step: 0
            property real previousCoverage: 0
            function ratio(a, b) {
                const la = Theme.luminance(a), lb = Theme.luminance(b)
                return (Math.max(la, lb)+0.05)/(Math.min(la, lb)+0.05)
            }
            onTriggered: {
                const test = Math.floor(step / 2)
                if (step % 2 === 0) {
                    Theme.uiStyle = "glass"
                    Theme.glassOpacity = [0.5, 0.75, 1][test % 3]
                    Theme.glassAdaptive = false
                    Theme.matugenColors = test < 3
                        ? {bg:"#172027",fg:"#f0f3f5",fgMuted:"#bac3cb",accent:"#9bcfff",accent2:"#c8a9ff"}
                        : {bg:"#fffffa",fg:"#171b20",fgMuted:"#504b50",accent:"#434b6c",accent2:"#83465a"}
                    ++step; restart(); return
                }
                const plates = []
                for (const child of samples.children)
                    for (const item of child.children)
                        if (item.objectName === "glassPlate") plates.push(item)
                if (plates.length !== 2) {
                    console.error("WIDGET_GLASS_FAIL missing plates", plates.length)
                    Qt.quit(); return
                }
                const p = plates[0], fill = p.glassTop, ink = Theme.readableInk(Theme.fg, p.inkReference)
                const accents = [p.readableAccent(Theme.accent), p.readableAccent(Theme.accent2)]
                const backdrops = ["#000000", "#ffffff"].map(bg => Qt.tint(bg, fill))
                if (p.glassAlpha < 0.5 || fill.a < p.glassAlpha - 0.006 || fill.a >= 1
                    || test % 3 === 0 && p.glassAlpha >= 0.90
                    || test % 3 !== 0 && p.glassAlpha <= previousCoverage
                    || [ink].concat(accents).some(c => backdrops.some(bg => ratio(c, bg) < 4.5))) {
                    console.error("WIDGET_GLASS_FAIL", test, p.glassAlpha, fill, ink, accents)
                    Qt.quit(); return
                }
                previousCoverage = p.glassAlpha
                samples.grabToImage(result => {
                    const name = "widget-glass-" + test
                    if (result.saveToFile(Quickshell.env("HOME") + "/" + name + ".png"))
                        console.log("WIDGET_GLASS_FRAME", test,
                            JSON.stringify({dark: String(backdrops[0]), light: String(backdrops[1]), ink: String(ink)}))
                    if (++sequence.step === 12) Qt.quit(); else sequence.restart()
                })
            }
        }
    }
}
