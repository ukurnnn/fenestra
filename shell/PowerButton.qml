import QtQuick
import Quickshell

Item {
    id: root
    readonly property var hostPanel: root.QsWindow.window
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    property string icon: "󰐥"
    property var target: null

    Accessible.role: Accessible.Button
    Accessible.name: I18n.t("Меню питания", "Power menu")
    Accessible.onPressAction: toggleMenu()
    function toggleMenu() {
        if (!target) return
        if (typeof target.toggleFromBar === "function") target.toggleFromBar(root.hostPanel?.screen)
        else target.visible = !target.visible
    }

    function cycleProfile() {
        if (!PowerProfileService.available) return
        var ps = PowerProfileService.profiles && PowerProfileService.profiles.length > 0 ? PowerProfileService.profiles : ["power-saver", "balanced", "performance"]
        var idx = ps.indexOf(PowerProfileService.current)
        PowerProfileService.setProfile(ps[(idx + 1) % ps.length])
    }

    BarStatusChip {
        id: row
        anchors.centerIn: parent
        icon: root.icon
        text: PowerProfileService.available ? PowerProfileService.iconFor(PowerProfileService.current || "balanced") : ""
        tone: powerArea.containsMouse ? Theme.red : Theme.accent
        hovered: powerArea.containsMouse
        pressed: powerArea.pressed
    }

    MouseArea {
        id: powerArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) { root.cycleProfile(); return }
            root.toggleMenu()
        }
    }
}
