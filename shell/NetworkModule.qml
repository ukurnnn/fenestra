import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    implicitWidth: contentRow.implicitWidth
    implicitHeight: 24

    property var popup: null
    property bool monitoring: true

    property string connType: "none"
    property string ssid: ""
    property int signal: -1
    readonly property bool toolAvailable: Dependencies.available("network")

    // Один вызов вместо двух отдельных nmcli-процессов
    Process {
        id: netProc
        command: ["bash", "-c",
            "nmcli -t -f TYPE,CONNECTION,STATE device | grep ':connected$' | head -1; " +
            "nmcli -t -f IN-USE,SIGNAL dev wifi | grep '^\\*' | head -1 | cut -d: -f2"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = this.text.trim().split("\n").filter(l => l !== "")
                var line = (lines[0] || "").trim()
                root.signal = (lines[1] !== undefined && lines[1] !== "" && !isNaN(parseInt(lines[1]))) ? parseInt(lines[1]) : -1

                if (line === "") {
                    root.connType = "none"
                    root.ssid = ""
                    return
                }
                var parts = line.split(":")
                var type = parts[0] || ""
                if (type.indexOf("wifi") !== -1) {
                    root.connType = "wifi"
                    root.ssid = parts[1] || ""
                } else if (type.indexOf("ethernet") !== -1) {
                    root.connType = "ethernet"
                    root.ssid = ""
                } else {
                    root.connType = "none"
                    root.ssid = ""
                }
            }
        }
    }

    Timer {
        interval: 3000
        running: root.monitoring && root.toolAvailable
        triggeredOnStart: true
        repeat: true
        onTriggered: if (!netProc.running) netProc.running = true
    }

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

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            color: mouseArea.containsMouse || (root.popup && root.popup.visible) ? Theme.yellow : root.stateColor
            font.family: FontConfig.family
            font.pixelSize: Math.round((15) * FontConfig.scale)
            Behavior on color { ColorAnimation { duration: Theme.motionLayout } }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: {
                if (root.connType === "none") return I18n.offline
                if (root.connType === "ethernet") return "Ethernet"
                return root.ssid !== "" ? root.ssid : "Wi-Fi"
            }
            color: mouseArea.containsMouse || (root.popup && root.popup.visible) ? Theme.yellow : Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 150)
            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.popup) root.popup.visible = !root.popup.visible
        }
    }
}
