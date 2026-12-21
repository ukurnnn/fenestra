import QtQuick
import Quickshell

Item {
    id: root
    implicitWidth: 32
    implicitHeight: 24

    Text {
        anchors.centerIn: parent
        text: Theme.isDark ? "󰖙" : "󰖚"
        color: switchArea.containsMouse ? Theme.yellow : Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round((15) * FontConfig.scale)
        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
    }

    MouseArea {
        id: switchArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Theme.toggle()
    }
}
