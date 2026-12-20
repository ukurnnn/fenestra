import QtQuick

// Sample only the reserved strip plus a margin for the curved rim.
// The children still use the full screen aspect ratio.
GlassSource {
    id: capture
    required property string wallpaper
    required property real screenHeight
    readonly property bool ready: wallpaper === "" || image.status === Image.Ready
    sourceItem: ready ? strip : null
    blurRadius: 0.072 * 40

    Item {
        id: strip
        visible: false
        width: capture.width
        height: capture.height + 32
        Silk {
            visible: capture.wallpaper === ""
            width: strip.width
            height: capture.screenHeight
        }
        Image {
            id: image
            width: strip.width
            height: capture.screenHeight
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            source: capture.wallpaper === "native" ? "" : capture.wallpaper
        }
    }
}
