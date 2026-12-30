import QtQuick
import Quickshell

Item {
    id: root
    readonly property var hostPanel: root.QsWindow.window
    implicitWidth: contentRow.implicitWidth
    implicitHeight: contentRow.implicitHeight

    property var popup: null

    Accessible.role: Accessible.Button
    Accessible.name: I18n.t("Монитор системы", "System monitor")
    Accessible.description: "CPU " + cpuChip.text + " · RAM " + ramChip.text
    Accessible.onPressAction: if (root.popup) root.popup.toggleFromBar(root.hostPanel?.screen)

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: Math.round(4 * FontConfig.scale)

        BarStatusChip {
            id: cpuChip
            icon: "󰍛"
            text: SystemStats.cpuUsage.toFixed(0) + "%"
            reserveText: "100%"
            tone: SystemStats.cpuUsage > 80 ? Theme.red
                : SystemStats.cpuUsage > 50 ? Theme.yellow : Theme.accent
            hovered: mouse.containsMouse || !!root.popup?.visible
            pressed: mouse.pressed
        }
        BarStatusChip {
            id: ramChip
            icon: "󰘚"
            text: SystemStats.ramUsage.toFixed(0) + "%"
            reserveText: "100%"
            tone: SystemStats.ramUsage > 80 ? Theme.red
                : SystemStats.ramUsage > 50 ? Theme.yellow : Theme.accent2
            hovered: mouse.containsMouse || !!root.popup?.visible
            pressed: mouse.pressed
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (root.popup) root.popup.toggleFromBar(root.hostPanel?.screen)
    }
}
