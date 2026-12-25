pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../shell"

ShellRoot {
    Window {
        id: preview
        visible: true
        width: 180
        height: 900
        color: Theme.bg

        QtObject {
            id: audio
            property var sinkAudio: ({volume: .999, muted: false})
            property var sourceAudio: ({volume: .99, muted: true})
        }
        QtObject {
            id: media
            property bool playing: true
            property string trackText: "A deliberately very long test media title"
        }
        QtObject {
            id: network
            property string connType: "wifi"
            property string ssid: "A deliberately very long SSID"
            property string icon: "󰤨"
            property int signal: 65
            property color stateColor: Theme.green
        }
        QtObject {
            id: weather
            property string condition: "sunny"
            property string weatherText: "+25°C"
            function weatherIcon(s) { return "󰖙" }
        }
        QtObject {
            id: clock
            property date date: new Date(2026, 11, 25, 12, 34)
        }
        QtObject {
            id: activity
            property bool updatesShown: false
            property bool timerShown: false
            property bool dndShown: false
            property bool devicesShown: false
            property bool operationShown: false
        }
        BarSideRail {
            id: rail
            panelWindow: preview
            mediaSource: media
            audioSource: audio
            networkSource: network
            weatherSource: weather
            clockSource: clock
            activities: activity
            anchors.horizontalCenter: parent.horizontalCenter
            width: BarConfig.panelThickness
            height: preview.height
        }
        Timer {
            id: cycle
            running: true
            interval: 60
            property int step: 0
            property var families: ["classic", "glass", "material"]
            property var styles: ["islands", "monolithic", "full", "dynamic"]
            property var edges: ["left", "right"]
            property var tiles: ["workspaces", "window", "mpris", "clock", "volume", "sysmon",
                                 "updates", "layout", "network", "power"]
            property bool inspecting: false
            function find(node, name) {
                if (!node) return null
                if (node.objectName === name) return node
                for (const child of node.children || []) {
                    const result = find(child, name)
                    if (result) return result
                }
                return null
            }
            function within(node, tile) {
                if (!node || !node.visible) return true
                const p = node.mapToItem(tile, 0, 0)
                return p.x >= -.5 && p.y >= -.5 && p.x + node.width <= tile.width + .5
                    && p.y + node.height <= tile.height + .5
            }
            function label(tile, name) {
                return find(rail.itemFor(tile), name)
            }
            function fail(message) {
                console.error("SIDE_RAIL_FAIL", step, message)
                Qt.quit()
            }
            function check() {
                const c = step % 48
                const compact = BarConfig.compact
                const volume = rail.itemFor("volume")
                const ram = rail.itemFor("sysmon")
                if (!volume || !ram || !rail.itemFor("clock")) return false
                for (const id of tiles) {
                    const item = rail.itemFor(id)
                    if (!item || !item.visible || item.width <= 0 || item.height < 30 * FontConfig.scale) {
                        fail("missing or undersized tile " + id); return false
                    }
                    const scroller = rail.children.find(child => child.contentY !== undefined)
                    const p = item.mapToItem(scroller.contentItem, 0, 0)
                    if (p.x < -.5 || p.x + item.width > scroller.width + .5) {
                        fail("tile overflows viewport " + id); return false
                    }
                    for (const name of ["sideTileContent", "sideCompactMeter", "sideMainMetric", "sideSecondaryMetric",
                                        "sideTime", "sideDate", "sideWeather", "sideGlyph", "sideTitle"]) {
                        if (!within(find(item, name), item)) {
                            fail("child overflows tile " + id + " " + name); return false
                        }
                    }
                }
                if (!compact) {
                    if (label("volume", "sideMainMetric").value !== "100%"
                        || label("volume", "sideSecondaryMetric").value !== "99%"
                        || label("sysmon", "sideSecondaryMetric").value === ""
                        || label("clock", "sideTime").text !== "12:34"
                        || label("clock", "sideDate").text !== "25.12"
                        || label("clock", "sideWeather").value !== "+25°"
                        || label("network", "sideMainMetric").value.includes("%")
                        || !rail.itemFor("network").fullDescription.includes("long SSID")) {
                        fail("wrong status values"); return false
                    }
                    for (const [id, name] of [["volume", "sideMainMetric"], ["sysmon", "sideMainMetric"],
                             ["network", "sideMainMetric"], ["updates", "sideMainMetric"], ["power", "sideMainMetric"],
                             ["volume", "sideSecondaryMetric"], ["sysmon", "sideSecondaryMetric"], ["clock", "sideWeather"]]) {
                        const row = label(id, name), glyph = find(row, "sideMetricIcon")
                        const value = find(row, "sideMetricValue")
                        if (!row.visible || value.truncated || !within(glyph, row) || !within(value, row)) {
                            fail("clipped status row " + id + " " + name + " " + value.text
                                + " requestedFont=" + value.font.family + "/" + value.font.pixelSize
                                + " row=" + JSON.stringify([row.width, row.height])
                                + " glyph=" + JSON.stringify([glyph.x, glyph.y, glyph.width, glyph.height,
                                                             glyph.contentWidth, glyph.contentHeight])
                                + " label=" + JSON.stringify([value.x, value.y, value.width, value.height,
                                                             value.contentWidth, value.contentHeight, value.truncated]))
                            return false
                        }
                    }
                } else {
                    for (const id of ["volume", "sysmon", "network"]) {
                        if (!label(id, "sideCompactMeter").visible || label(id, "sideTileContent").visible) {
                            fail("compact ring unavailable " + id); return false
                        }
                    }
                }
                return true
            }
            onTriggered: {
                if (step === 96) {
                    preview.height = 240
                    BarConfig.style = "monolithic"
                    BarConfig.position = "right"
                    BarConfig.compact = false
                    step = 97; restart(); return
                }
                if (step === 97) {
                    const f = rail.children.find(child => child.contentY !== undefined)
                    const thumb = find(rail, "sideScrollThumb")
                    if (!f.interactive || !thumb.visible || rail.backgroundItem.y !== Math.round(3 * rail.uiScale)
                        || rail.backgroundItem.height !== rail.height - 2 * rail.backgroundItem.y) {
                        fail("overflow doesn't retain a stationary background/scroll indicator"); return
                    }
                    f.contentY = f.contentHeight - f.height
                    step = 98; restart(); return
                }
                if (step === 98) {
                    const f = rail.children.find(child => child.contentY !== undefined)
                    const thumb = find(rail, "sideScrollThumb")
                    if (Math.abs(thumb.y + thumb.height - f.height - f.y) > 1
                        || rail.backgroundItem.y !== Math.round(3 * rail.uiScale)) {
                        fail("overflow indicator doesn't follow scroll"); return
                    }
                    console.log("SIDE_RAIL_OVERFLOW_OK")
                    // Even on an Arch machine with Nerd Fonts installed,
                    // exercise the wider/taller fresh-install fallback.
                    preview.height = 900
                    BarConfig.style = "dynamic"
                    BarConfig.position = "right"
                    FontConfig.savedScale = 1
                    FontConfig.savedFamily = "DejaVu Sans"
                    step = 99; restart(); return
                }
                if (step === 99) {
                    if (!check()) { Qt.quit(); return }
                    console.log("SIDE_RAIL_FALLBACK_OK")
                    Qt.quit(); return
                }
                if (!inspecting) {
                    const c = step % 48
                    Theme.sheenEnabled = false
                    NiriService.allWorkspaces = [
                        {id: 1, idx: 1, output: preview.screen?.name ?? "", is_active: true},
                        {id: 2, idx: 2, output: preview.screen?.name ?? "", is_active: false},
                        {id: 3, idx: 3, output: preview.screen?.name ?? "", is_active: false}
                    ]
                    Theme.uiStyle = families[Math.floor(c / 16)]
                    BarConfig.style = styles[Math.floor(c / 4) % 4]
                    BarConfig.position = edges[Math.floor(c / 2) % 2]
                    FontConfig.savedScale = c % 2 ? 1.5 : 1
                    BarConfig.compact = step >= 48
                    inspecting = true
                    restart()
                    return
                }
                if (!check()) { Qt.quit(); return }
                console.log("SIDE_RAIL_OK", step)
                // Capture both sides at 100/150% in all three families.
                // Two additional Material Dynamic frames show the actual
                // mirrored edge notch without rendering the entire matrix.
                if ((step < 48 && step % 16 < 4) || step === 44 || step === 46) {
                    const name = "sidebar-" + BarConfig.effectivePosition + "-" + BarConfig.style + "-"
                        + Theme.uiStyle + "-" + Math.round(FontConfig.scale * 100)
                    rail.grabToImage(result => {
                        if (result.saveToFile(Quickshell.env("HOME") + "/" + name + ".png"))
                            console.log("SIDE_RAIL_FRAME", name)
                        ++cycle.step; cycle.inspecting = false; cycle.restart()
                    })
                } else { ++step; inspecting = false; restart() }
            }
        }
    }
}
