import QtQuick
import Quickshell
import "components" as Glass

// The demo's lens is 564 / 7.05 = 80 logical pixels high. Render the
// popup transport at the same scale, including the surrounding wallpaper.
ShellRoot {
    FloatingWindow {
        visible: true
        implicitWidth: 564
        implicitHeight: 338

        Item {
            id: frame
            width: 564
            height: 338
            enabled: false
            Glass.Silk { anchors.fill: parent }
            Glass.Transport {
                anchors.centerIn: parent
                width: 344
                height: 80
                light: 0
            }
            Glass.LensDemo {
                id: preview
                anchors.fill: parent
                light: 0
            }
        }

        Timer {
            id: capture
            interval: 500
            running: true
            onTriggered: frame.grabToImage(result => {
                const name = preview.visible ? "preview.ppm" : "player.ppm"
                if (!result.saveToFile(name) || !preview.visible) {
                    Qt.quit()
                    return
                }
                preview.visible = false
                capture.restart()
            }, Qt.size(frame.width, frame.height))
        }
    }
}
