import QtQuick
import Quickshell

Item {
    id: root
    readonly property var hostPanel: root.QsWindow.window
    implicitWidth: contentRow.implicitWidth
    implicitHeight: contentRow.implicitHeight

    property var popup: null
    readonly property bool popupHere: !!popup?.visible && popup.screen === root.hostPanel?.screen
    signal settingsRequested()
    property bool monitoring: true

    readonly property bool subscribed: monitoring
    Component.onCompleted: BarNetworkService.attach(root)
    Component.onDestruction: BarNetworkService.detach(root)

    readonly property string connType: BarNetworkService.connType
    readonly property string ssid: BarNetworkService.ssid
    readonly property int signal: BarNetworkService.signal
    readonly property bool toolAvailable: BarNetworkService.toolAvailable

    readonly property string icon: {
        if (root.connType === "none") return "󰖪"
        if (root.connType === "ethernet") return "󰈀"
        if (root.signal >= 75) return "󰤨"
        if (root.signal >= 50) return "󰤥"
        if (root.signal >= 25) return "󰤢"
        return "󰤟"
    }

    readonly property color stateColor: {
        if (root.connType === "none") return Theme.red
        if (root.connType === "ethernet") return Theme.accent
        return Theme.green
    }

    Accessible.role: Accessible.Button
    Accessible.name: I18n.t("Сеть", "Network")
    Accessible.description: contentRow.text
    Accessible.onPressAction: if (root.popup) root.popup.toggleFromBar(root.hostPanel?.screen)

    BarStatusChip {
        id: contentRow
        anchors.centerIn: parent
        icon: root.icon
        text: root.connType === "none" ? I18n.offline : root.connType === "ethernet" ? "Ethernet"
            : root.ssid !== "" ? root.ssid : "Wi-Fi"
        tone: root.stateColor
        hovered: mouseArea.containsMouse || root.popupHere
        pressed: mouseArea.pressed
    }

    BarHint {
        hovered: mouseArea.containsMouse && !mouseArea.pressed && !root.popupHere
        label: I18n.t("Сеть · правая кнопка — настройки", "Network · right-click for settings")
    }
    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: e => {
            if (e.button === Qt.RightButton) root.settingsRequested()
            else if (root.popup) root.popup.toggleFromBar(root.hostPanel?.screen)
        }
    }
}
