// 24-unit line icons for feedback: not dependent on Nerd Font availability.
import QtQuick
import QtQuick.Shapes

Item {
    id: glyph
    required property string kind
    required property color ink
    property bool muted: false
    implicitWidth: 24
    implicitHeight: 24
    readonly property string lines: {
        switch (kind) {
        case "microphone": return "M9 10V6a3 3 0 0 1 6 0v4a3 3 0 0 1-6 0z M6 10v1a6 6 0 0 0 12 0v-1 M12 17v4 M9 21h6"
        case "brightness": return "M16.4 12a4.4 4.4 0 1 1-8.8 0 4.4 4.4 0 1 1 8.8 0z M12 2v2 M12 20v2 M2 12h2 M20 12h2 M5 5l1.5 1.5 M17.5 17.5L19 19 M5 19l1.5-1.5 M17.5 6.5L19 5"
        case "layout": return "M3 5.5h18v13H3z M6.5 9h1 M10.5 9h1 M14.5 9h1 M6.5 12.5h1 M10.5 12.5h1 M14.5 12.5h1 M8 16h8"
        case "close": return "M6 6l12 12 M18 6L6 18"
        case "check": return "M5 12l4.3 4.3L19.6 6.6"
        case "route": return "M3 8h13l-3.5-3.5 M21 16H8l3.5 3.5"
        case "mixer": return "M4 6h7 M15 6h5 M4 12h1 M9 12h11 M4 18h10 M18 18h2 M11 3.5v5 M7 9.5v5 M16 15.5v5"
        case "headphones": return "M4 14v-2a8 8 0 0 1 16 0v2 M4 13h3v7H5a1 1 0 0 1-1-1z M20 13h-3v7h2a1 1 0 0 0 1-1z"
        default: return "M3 9h4l5-4v14l-5-4H3z" + (muted ? " M16 9l5 6 M21 9l-5 6" : " M15 8.5a5 5 0 0 1 0 7 M18 5.5a9 9 0 0 1 0 13")
        }
    }
    Item {
        anchors.centerIn: parent
        width: 24; height: 24
        scale: Math.min(glyph.width, glyph.height) / 24
        Shape {
            anchors.fill: parent
            ShapePath {
                strokeColor: glyph.ink; strokeWidth: 1.7; fillColor: "transparent"
                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                PathSvg { path: glyph.lines + (glyph.kind === "microphone" && glyph.muted ? " M3 3l18 18" : "") }
            }
        }
    }
}
