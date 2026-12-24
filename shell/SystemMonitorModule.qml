import QtQuick
import Quickshell

Item {
    id: root
    implicitWidth: contentRow.implicitWidth
    implicitHeight: 24

    property var popup: null

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 12

        Text {
            text: "󰍛  " + SystemStats.cpuUsage.toFixed(0) + "%"
            color: SystemStats.cpuUsage > 80 ? Theme.barStatusInk(Theme.red)
                 : SystemStats.cpuUsage > 50 ? Theme.barStatusInk(Theme.yellow)
                 : Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((15) * FontConfig.scale)
            Behavior on color { ColorAnimation { duration: Theme.motionLayout } }
        }

        Text {
            text: "󰘚  " + SystemStats.ramUsage.toFixed(0) + "%"
            color: SystemStats.ramUsage > 80 ? Theme.barStatusInk(Theme.red)
                 : SystemStats.ramUsage > 50 ? Theme.barStatusInk(Theme.yellow)
                 : Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((15) * FontConfig.scale)
            Behavior on color { ColorAnimation { duration: Theme.motionLayout } }
        }
    }

    MouseArea {
        anchors.fill: contentRow
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (root.popup) root.popup.toggleFromBar()
    }
}
