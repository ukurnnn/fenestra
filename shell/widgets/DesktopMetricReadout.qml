pragma ComponentBehavior: Bound
import QtQuick
import ".."

// One typographic scale for the dial, the history and the text-only face.
// Whole numbers stay steady as the sampler changes; % is a unit, not a headline.
Item {
    id: root
    property string label: ""
    property string detail: ""
    property real value: -1
    property real uiScale: 1
    property bool alignRight: false
    property bool onWallpaper: false
    property color readingFill: Theme.bg
    property color accent: Theme.accent
    readonly property color ink: onWallpaper ? Theme.fg : Theme.readableInk(Theme.fg, readingFill)
    readonly property color secondaryInk: onWallpaper ? Theme.fg : Theme.readableInk(Theme.fgMuted, readingFill)
    readonly property color valueInk: !onWallpaper && Theme.materialActive
        ? Theme.readableInk(accent, readingFill) : ink
    readonly property real typeScale: FontConfig.scale * uiScale
    readonly property bool available: Number.isFinite(value) && value >= 0
    readonly property string number: available ? String(Math.round(Math.min(100, value))) : "—"
    implicitWidth: Math.max(nameText.implicitWidth, reading.width, description.implicitWidth)
    implicitHeight: description.y + description.implicitHeight

    // A one-pixel counter-colour edge survives both bright and dark wallpapers
    // without an offscreen blur layer. Other faces sit on their reading surface.
    component Ink: Text {
        font.family: FontConfig.family
        textFormat: Text.PlainText
        style: root.onWallpaper ? Text.Outline : Text.Normal
        styleColor: Theme.luminance(Theme.fg) > 0.18 ? "#b9000000" : "#d8ffffff"
        horizontalAlignment: root.alignRight ? Text.AlignRight : Text.AlignLeft
        wrapMode: Text.NoWrap
    }

    Ink {
        id: nameText
        width: parent.width
        text: root.label
        color: root.secondaryInk
        font.pixelSize: Math.max(1, Math.round(14 * root.typeScale))
        font.weight: Font.Medium
    }
    Item {
        id: reading
        x: root.alignRight ? parent.width - width : 0
        y: nameText.implicitHeight + 2 * root.typeScale
        width: digits.implicitWidth + (unit.visible ? unit.implicitWidth + 3 * root.typeScale : 0)
        height: digits.implicitHeight
        Ink {
            id: digits
            text: root.number
            color: root.valueInk
            font.pixelSize: Math.max(1, Math.round(36 * root.typeScale))
            font.weight: Font.DemiBold
            font.features: ({"tnum": 1})
            font.letterSpacing: -1.2 * root.typeScale
        }
        Ink {
            id: unit
            anchors.left: digits.right
            anchors.leftMargin: 3 * root.typeScale
            anchors.baseline: digits.baseline
            visible: root.available
            text: "%"
            color: root.secondaryInk
            font.pixelSize: Math.max(1, Math.round(17 * root.typeScale))
            font.weight: Font.Medium
        }
    }
    Ink {
        id: description
        width: parent.width
        y: reading.y + reading.height + 2 * root.typeScale
        text: root.detail
        color: root.secondaryInk
        font.pixelSize: Math.max(1, Math.round(12 * root.typeScale))
        font.features: ({"tnum": 1})
    }
}
