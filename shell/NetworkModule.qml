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

    // Terse nmcli escapes both colons and backslashes, including in interface
    // names. Keep the connection label intact instead of splitting it on ':'.
    function unescapeField(value) { return value.replace(/\\([\\:])/g, "$1") }

    function sampleDevice(text) {
        for (const line of text.split("\n")) {
            const row = /^(wifi|ethernet):connected(?: \(externally\))?:((?:\\.|[^:\\])+):(.*)$/.exec(line)
            if (!row) continue
            if (row[1] === "wifi") {
                wifiProc.connection = unescapeField(row[3])
                wifiProc.command = ["nmcli", "-t", "-f", "IN-USE,SIGNAL", "device", "wifi", "list",
                                    "ifname", unescapeField(row[2]), "--rescan", "no"]
                wifiProc.running = true
            } else {
                root.connType = "ethernet"
                root.ssid = ""
                root.signal = -1
            }
            return
        }
        root.connType = "none"
        root.ssid = ""
        root.signal = -1
    }

    // One direct query per tick on Ethernet or offline. Wi-Fi alone needs a
    // second cached query; a read-only status indicator must not trigger scans.
    Process {
        id: netProc
        command: ["nmcli", "-t", "-f", "TYPE,STATE,DEVICE,CONNECTION", "device", "status"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector { id: devices }
        onExited: (code, status) => {
            if (root.monitoring) root.sampleDevice(code === 0 && status === 0 ? devices.text : "")
        }
    }

    Process {
        id: wifiProc
        property string connection: ""
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector { id: accessPoints }
        onExited: (code, status) => {
            if (!root.monitoring) return
            const row = code === 0 && status === 0 ? /^\*:(\d{1,3})$/m.exec(accessPoints.text) : null
            root.connType = "wifi"
            root.ssid = connection
            root.signal = row ? Math.min(100, Number(row[1])) : -1
        }
    }

    Timer {
        interval: 3000
        running: root.monitoring && root.toolAvailable
        triggeredOnStart: true
        repeat: true
        onTriggered: if (!netProc.running && !wifiProc.running) netProc.running = true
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
            color: mouseArea.containsMouse || (root.popup && root.popup.visible) ? Theme.barStatusInk(Theme.yellow) : Theme.barStatusInk(root.stateColor)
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
            color: mouseArea.containsMouse || (root.popup && root.popup.visible) ? Theme.barStatusInk(Theme.yellow) : Theme.fg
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
            if (root.popup) root.popup.toggleFromBar()
        }
    }
}
