import QtQuick
import Quickshell

Item {
    id: root
    implicitWidth: row.implicitWidth + 8
    implicitHeight: 24

    property string icon: "󰐥"
    property var target: null

    Accessible.role: Accessible.Button
    Accessible.name: I18n.t("Меню питания", "Power menu")
    Accessible.onPressAction: toggleMenu()
    function toggleMenu() {
        if (!target) return
        if (typeof target.toggleFromBar === "function") target.toggleFromBar()
        else target.visible = !target.visible
    }

    function cycleProfile() {
        if (!PowerProfileService.available) return
        var ps = PowerProfileService.profiles && PowerProfileService.profiles.length > 0 ? PowerProfileService.profiles : ["power-saver", "balanced", "performance"]
        var idx = ps.indexOf(PowerProfileService.current)
        PowerProfileService.setProfile(ps[(idx + 1) % ps.length])
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4

        Text {
            text: root.icon
            color: powerArea.containsMouse ? Theme.red : Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((15) * FontConfig.scale)
            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
        }

        Text {
            visible: PowerProfileService.available
            text: PowerProfileService.iconFor(PowerProfileService.current || "balanced")
            color: powerArea.containsMouse ? Theme.accent : Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round((12) * FontConfig.scale)
            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
        }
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
