import QtQuick

// A display outline plus an inset rail: direction comes from its actual position,
// not a font-specific glyph or a rotation (the display always stays landscape).
Rectangle {
    id: screen

    required property string edge
    required property color ink
    property real sizeScale: 1
    property bool dock: false

    readonly property bool verticalRail: edge === "left" || edge === "right"
    readonly property int inset: Math.max(2, Math.round(3 * sizeScale))
    readonly property int stroke: Math.max(1, Math.round(sizeScale))
    readonly property int thickness: Math.max(2, Math.round(3 * sizeScale))
    implicitWidth: Math.round(24 * sizeScale)
    implicitHeight: Math.round(18 * sizeScale)
    radius: Math.round(3 * sizeScale)
    color: "transparent"
    border.color: ink
    border.width: stroke
    Accessible.ignored: true

    Rectangle {
        width: screen.verticalRail ? screen.thickness : screen.dock ? screen.width * 0.45 : screen.width - 2 * screen.inset
        height: !screen.verticalRail ? screen.thickness : screen.dock ? screen.height * 0.45 : screen.height - 2 * screen.inset
        x: !screen.verticalRail ? (screen.width - width) / 2 : screen.edge === "right" ? screen.width - screen.inset - width : screen.inset
        y: screen.verticalRail ? (screen.height - height) / 2 : screen.edge === "bottom" ? screen.height - screen.inset - height : screen.inset
        radius: Math.round(screen.sizeScale)
        color: screen.ink
    }
}
