pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

BarService {
    id: root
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
            if (root.requested) root.sampleDevice(code === 0 && status === 0 ? devices.text : "")
        }
    }

    Process {
        id: wifiProc
        property string connection: ""
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector { id: accessPoints }
        onExited: (code, status) => {
            if (!root.requested) return
            const row = code === 0 && status === 0 ? /^\*:(\d{1,3})$/m.exec(accessPoints.text) : null
            root.connType = "wifi"
            root.ssid = connection
            root.signal = row ? Math.min(100, Number(row[1])) : -1
        }
    }

    Timer {
        interval: 3000
        running: root.requested && root.toolAvailable
        triggeredOnStart: true
        repeat: true
        onTriggered: if (!netProc.running && !wifiProc.running) netProc.running = true
    }
}
