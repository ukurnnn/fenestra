pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "WidgetGeometry.js" as Geometry

// A cached, repeating four-cell texture, not an output-sized Canvas. Fixed
// clip delegates simply move when a widget moves. Mapped only in edit mode;
// neither clicks nor keyboard focus ever land here (even during widget drag).
PanelWindow {
    id: guides
    required property rect safeRect
    required property rect ownRect
    required property rect peerRect
    required property int step
    anchors { left: true; right: true; top: true; bottom: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "fenestra-widget-edit-grid"
    mask: Region {}

    Item {
        id: layerContent
        x: guides.safeRect.x; y: guides.safeRect.y
        width: guides.safeRect.width; height: guides.safeRect.height
        readonly property int tileSize: Math.max(1, guides.step) * 4
        // Rasterize directly at the selected logical pitch; shrinking a fixed
        // SVG would blend the 1px dark/light pair into nothing on midtone photos.
        readonly property url texture: {
            const s = layerContent.tileSize / 4
            const size = layerContent.tileSize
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
        readonly property var regions: Geometry.guideRegions(guides.safeRect, guides.ownRect, guides.peerRect)

        Repeater {
            model: 15
            delegate: Item {
                id: strip
                required property int index
                readonly property var box: layerContent.regions[index]
                x: box?.x ?? 0; y: box?.y ?? 0
                width: box?.w ?? 0; height: box?.h ?? 0
                visible: !!box
                clip: true
                Image {
                    // Top/left alignment keeps every piece phased to the same
                    // logical-pixel origin, including after fractional scaling.
                    x: -(strip.x % layerContent.tileSize)
                    y: -(strip.y % layerContent.tileSize)
                    width: strip.width - x
                    height: strip.height - y
                    horizontalAlignment: Image.AlignLeft
                    verticalAlignment: Image.AlignTop
                    source: layerContent.texture
                    sourceSize: Qt.size(layerContent.tileSize, layerContent.tileSize)
                    fillMode: Image.Tile
                }
                Rectangle {
                    x: -strip.x; y: -strip.y
                    width: layerContent.width; height: layerContent.height
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.glassTint(Theme.accent, 0.75)
                }
            }
        }
    }
}
