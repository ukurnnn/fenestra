import QtQuick
import QtQuick.Shapes

// Action and profile symbols remain legible without an optional icon font.
Item {
    id: glyph
    required property string kind
    required property color ink
    implicitWidth: 22
    implicitHeight: implicitWidth

    Shape {
        width: 24; height: 24
        x: (parent.width - 24 * scale) / 2
        y: (parent.height - 24 * scale) / 2
        scale: Math.min(parent.width, parent.height) / 24
        transformOrigin: Item.TopLeft
        ShapePath {
            fillColor: "transparent"
            strokeColor: glyph.ink
            strokeWidth: 1.8
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                path: ({
                    balanced: "M3 8h7 M15 8h6 M10 5.5h5v5h-5z M3 16h11 M19 16h2 M14 13.5h5v5h-5z",
                    "power-saver": "M19.5 4c-9 .1-14 3.8-14 10a5.5 5.5 0 0 0 5.5 5.5C17 19.5 20 12.5 19.5 4z M4 21l10-11",
                    performance: "M14.4 2.8 5.6 14H11l-1.3 7.2L18.6 10h-5.3z",
                    lock: "M8 10V7a4 4 0 0 1 8 0v3 M6 10h12v10H6z M12 14v2",
                    logout: "M10 4H5v16h5 M10 12h11 M17 8l4 4-4 4",
                    sleep: "M19.5 15.1A8 8 0 0 1 9 4.5a8 8 0 1 0 10.5 10.6Z",
                    restart: "M5 8a8 8 0 1 1-1 7 M5 3v5h5",
                    off: "M12 2.8v8.4 M7.7 5.6a8 8 0 1 0 8.6 0"
                })[glyph.kind] || ""
            }
        }
    }
}
