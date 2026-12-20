import Quickshell
import QtQuick
import "components"

ShellRoot {
    FloatingWindow {
        title: "Liquid Glass"
        implicitWidth: 1120
        implicitHeight: 672
        visible: true
        onClosed: Qt.quit()
        LensDemo {
            anchors.fill: parent
            onDismissed: Qt.quit()
        }
    }
}
