pragma ComponentBehavior: Bound
import QtQuick
import ".."

// The selected palette is shared by all three samples. Silhouette, density
// and surface treatment show what changing the panel style will affect.
Item {
    id: sample
    required property string styleId
    readonly property bool glass: styleId === "glass"
    readonly property bool material: styleId === "material"
    implicitWidth: Math.round(88 * FontConfig.scale)
    implicitHeight: Math.round(40 * FontConfig.scale)
    Accessible.ignored: true

    Rectangle {
        anchors.fill: parent
        color: Theme.bg
        radius: sample.material ? 12 : 5
    }
    Rectangle {
        visible: sample.glass
        x: parent.width * 0.12
        y: parent.height * 0.05
        width: parent.height * 0.9
        height: width
        radius: width / 2
        color: Theme.accent2
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: Math.round(5 * FontConfig.scale)
        radius: sample.material ? 10 : sample.glass ? 7 : 2
        color: sample.glass ? Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.55) : Theme.surface
        border.color: sample.glass ? Theme.fg : Theme.surface1
        Rectangle {
            x: 4; y: 4
            height: parent.height - 8
            width: parent.width * 0.24
            radius: sample.material ? 6 : 2
            color: sample.glass ? Qt.rgba(1,1,1,0.3) : Theme.surface1
        }
        Rectangle {
            x: parent.width * 0.4
            y: parent.height * 0.23
            width: parent.width * 0.46
            height: parent.height * (sample.material ? 0.3 : 0.18)
            radius: sample.material || sample.glass ? height / 2 : 1
            color: Theme.accent
        }
        Rectangle {
            x: parent.width * 0.4
            y: parent.height * 0.65
            width: parent.width * 0.31
            height: 2
            color: Theme.fgMuted
        }
    }
}
