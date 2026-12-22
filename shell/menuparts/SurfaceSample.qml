pragma ComponentBehavior: Bound
import QtQuick
import ".."

// A static sample of the same two overlapping surfaces in each interface
// style. All samples use the current palette; selecting one never swaps it.
Rectangle {
    id: sample
    required property string kind
    readonly property bool glass: kind === "glass"
    readonly property bool material: kind === "material"
    readonly property real unit: Math.min(width / 68, height / 45)
    readonly property real corner: material ? 6 : glass ? 5 : 1
    color: Qt.tint(Theme.bg, Qt.rgba(Theme.paletteAccent.r, Theme.paletteAccent.g, Theme.paletteAccent.b, glass ? .22 : .07))
    radius: 8 * unit
    clip: true
    Accessible.ignored: true
    Rectangle {
        x: 7 * sample.unit; y: 7 * sample.unit; width: 40 * sample.unit; height: 23 * sample.unit
        radius: sample.corner * sample.unit
        color: sample.glass ? Theme.accent2 : sample.material ? Theme.surface1 : Theme.bg
        border.width: sample.material ? 0 : 1; border.color: sample.glass ? Theme.accent2 : Theme.overlay
    }
    Rectangle {
        x: 19 * sample.unit; y: 15 * sample.unit; width: 41 * sample.unit; height: 23 * sample.unit
        radius: sample.corner * sample.unit
        color: sample.glass ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, .58) : sample.material ? Theme.paletteAccent : Theme.surface
        border.width: sample.material ? 0 : 1; border.color: sample.glass ? Theme.fg : Theme.fgMuted

        Rectangle {
            x: 5 * sample.unit; y: 5 * sample.unit
            width: sample.material ? 16 * sample.unit : 30 * sample.unit; height: (sample.material ? 5 : 2) * sample.unit
            radius: height / 2
            color: sample.material ? Theme.readableInk(Theme.bg, Theme.paletteAccent) : Theme.fg
        }
        Rectangle {
            x: 5 * sample.unit; y: 13 * sample.unit; width: 20 * sample.unit; height: 2 * sample.unit
            radius: height / 2
            color: sample.material ? Theme.readableInk(Theme.bg, Theme.paletteAccent) : Theme.fgMuted
        }
    }
}
