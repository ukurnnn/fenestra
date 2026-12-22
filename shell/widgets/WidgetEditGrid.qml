pragma ComponentBehavior: Bound
import QtQuick
import ".."
import "WidgetGeometry.js" as Geometry

// A cached, repeating four-cell texture, not an output-sized Canvas. Fixed
// clip delegates simply move when a widget moves. This item has no pointer
// handlers, extra Wayland surface, animations or frame timer.
Item {
    id: root
    required property rect safeRect
    required property rect ownRect
    required property rect peerRect
    required property int step
    readonly property int tileSize: Math.max(1, step) * 4
    // Rasterize directly at the selected logical pitch; shrinking a fixed
    // SVG would blend the 1px dark/light pair into nothing on midtone photos.
    readonly property url texture: {
        const s = root.tileSize / 4
        const size = root.tileSize
        function rails(indices, offset, color, opacity) {
            let path = ""
            for (const i of indices) {
                const p = i * s + offset
                path += "M" + p + ",0v" + size + "M0," + p + "h" + size
            }
            return '<path d="' + path + '" stroke="' + color + '" opacity="' + opacity + '"/>'
        }
        const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="' + size + '" height="' + size
            + '" fill="none" stroke-width="1">'
            + rails([0], 1.5, "#142231", 0.44) + rails([0], 0.5, "#eff8ff", 0.48)
            + rails([1, 2, 3], 1.5, "#172632", 0.28) + rails([1, 2, 3], 0.5, "#f3f8ff", 0.28)
            + "</svg>"
        return "data:image/svg+xml," + encodeURIComponent(svg)
    }
    readonly property var regions: Geometry.guideRegions(safeRect, ownRect, peerRect)

    Repeater {
        model: 15
        delegate: Item {
            id: strip
            required property int index
            readonly property var box: root.regions[index]
            x: box?.x ?? 0; y: box?.y ?? 0
            width: box?.w ?? 0; height: box?.h ?? 0
            visible: !!box
            clip: true
            Image {
                // Top/left alignment keeps every piece phased to the same
                // logical-pixel origin, including after fractional scaling.
                x: -(strip.x % root.tileSize)
                y: -(strip.y % root.tileSize)
                width: strip.width - x
                height: strip.height - y
                horizontalAlignment: Image.AlignLeft
                verticalAlignment: Image.AlignTop
                source: root.texture
                sourceSize: Qt.size(root.tileSize, root.tileSize)
                fillMode: Image.Tile
            }
            Rectangle {
                x: -strip.x; y: -strip.y
                width: root.width; height: root.height
                color: "transparent"
                border.width: 1
                border.color: Theme.glassTint(Theme.accent, 0.75)
            }
        }
    }
}
