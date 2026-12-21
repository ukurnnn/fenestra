pragma ComponentBehavior: Bound
// Copied next to components/ in a temporary directory by test_glass.py.
import QtQuick
import Quickshell
import "../shell/liquid-glass/components"

ShellRoot {
    PanelWindow {
        implicitWidth: 480
        implicitHeight: 256
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}

        Item {
            id: frame
            width: 480
            height: 256
            Rectangle {
                id: ramp
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: "black" }
                    GradientStop { position: 1; color: "white" }
                }
            }
            GlassSource { id: tex; sourceItem: ramp; blurRadius: 0 }
            // Isolate texture displacement from tint, shading and lighting.
            component Lens: LiquidGlass {
                source: tex
                y: 28
                width: 200
                height: 200
                refractionStrength: 1.34 * height
                shadow: false
                interactiveLight: false
                frost: 0
                shade: 0
                density: 0
                chromaticAberration: 0
                rimStrength: 0
                specularStrength: 0
            }
            Lens { x: 20 }
            Lens { x: 260; radius: 16 }
        }
        Timer {
            interval: 500
            running: true
            onTriggered: frame.grabToImage(result => {
                if (result.saveToFile(Quickshell.env("EDGE_IMAGE"))) console.log("EDGE_IMAGE_OK")
                Qt.quit()
            })
        }
    }
}
