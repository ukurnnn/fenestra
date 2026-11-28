import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageNetwork
    property var cc: null
                            anchors.fill: parent
                            opacity: cc.currentPage === "network" ? 1 : 0
                            visible: opacity > 0
                            transform: Translate { x: cc.currentPage === "network" ? 0 : 12 }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }
                            clip: true
                            contentWidth: width
                            contentHeight: netCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: netCol
                                width: parent.width
                                spacing: 12

                                Rectangle {
                                    width: parent.width; radius: 12; color: Theme.surface
                                    implicitHeight: netStatusCol.implicitHeight + 20
                                    border.color: (cc.navZone === "content" && cc.contentFocusIndex === 0) ? Theme.accent : "transparent"
                                    border.width: (cc.navZone === "content" && cc.contentFocusIndex === 0) ? 1 : 0
                                    Column {
                                        id: netStatusCol
                                        anchors.fill: parent; anchors.margins: 10; spacing: 6
                                        Row {
                                            width: parent.width; spacing: 10
                                            Text {
                                                text: cc.netConnType === "none" ? "󰖪" : (cc.netConnType === "ethernet" ? "󰈀" : cc.netSignalIcon(cc.netSignal))
                                                color: cc.netConnType === "none" ? Theme.red : Theme.green
                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 22
                                            }
                                            Column {
                                                width: parent.width - 90; spacing: 2
                                                Text {
                                                    width: parent.width
                                                    text: cc.netConnType === "none" ? "Нет подключения" : (cc.netConnType === "ethernet" ? "Ethernet" : (cc.netSsid !== "" ? cc.netSsid : "Wi-Fi"))
                                                    color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; font.bold: true; elide: Text.ElideRight
                                                }
                                                Text {
                                                    width: parent.width
                                                    text: {
                                                        if (cc.netConnType === "none") return "Устройство не подключено"
                                                        var parts = []
                                                        if (cc.netDevice !== "") parts.push(cc.netDevice)
                                                        if (cc.netIpAddr !== "") parts.push(cc.netIpAddr)
                                                        if (cc.netConnType === "wifi" && cc.netSignal >= 0) parts.push(cc.netSignal + "%")
                                                        return parts.join("  ·  ")
                                                    }
                                                    color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; elide: Text.ElideRight
                                                }
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: cc.netScanning ? "󰑓" : "󰑐"
                                                color: netRefreshMouse.containsMouse ? Theme.hoverAccent() : Theme.fgMuted
                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                                                MouseArea { id: netRefreshMouse; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cc.refreshNetwork() }
                                            }
                                        }
                                    }
                                }

                                Item {
                                    width: parent.width
                                    readonly property int rows: Math.ceil(2 / tiles.cols)
                                    height: rows * 72 + Math.max(0, rows - 1) * 10

                                    GridLayout {
                                        id: tiles
                                        anchors.top: parent.top
                                        width: parent.width
                                        readonly property int tileW: 112
                                        readonly property int tileH: 72
                                        readonly property int gap: 10
                                        readonly property int cols: Math.max(1, Math.min(2, Math.floor((width + gap) / (tileW + gap))))
                                        columns: cols
                                        columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                                        rowSpacing: gap

                                        Item {
                                            Layout.preferredWidth: 112
                                            Layout.preferredHeight: 72
                                            Rectangle {
                                                width: 112; height: 72; radius: 14
                                                color: (pageNetwork.cc.netWifiEnabled || wifiToggleMouse.containsMouse) ? Theme.emphasis(pageNetwork.cc.netWifiEnabled, false, wifiToggleMouse.containsMouse) : Theme.surface
                                                border.color: (cc.navZone === "content" && cc.contentFocusIndex === 1) ? Theme.accent : Theme.surface1
                                                border.width: (cc.navZone === "content" && cc.contentFocusIndex === 1) ? 2 : 1
                                                Behavior on color { ColorAnimation { duration: 130 } }

                                                Column {
                                                    anchors.centerIn: parent
                                                    spacing: 6
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: cc.netWifiEnabled ? "󰖩" : "󰖪"
                                                        color: (cc.netWifiEnabled || wifiToggleMouse.containsMouse) ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20
                                                    }
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        width: 96; horizontalAlignment: Text.AlignHCenter
                                                        text: cc.netWifiEnabled ? "Wi-Fi: вкл" : "Wi-Fi: выкл"
                                                        color: (cc.netWifiEnabled || wifiToggleMouse.containsMouse) ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; elide: Text.ElideRight
                                                    }
                                                }
                                                MouseArea { id: wifiToggleMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cc.toggleWifiRadio() }
                                            }
                                        }
                                        Item {
                                            Layout.preferredWidth: 112
                                            Layout.preferredHeight: 72
                                            Rectangle {
                                                width: 112; height: 72; radius: 14
                                                color: openNetMouse.containsMouse ? Theme.emphasis(false, false, openNetMouse.containsMouse) : Theme.surface
                                                border.color: (cc.navZone === "content" && cc.contentFocusIndex === 2) ? Theme.accent : Theme.surface1
                                                border.width: (cc.navZone === "content" && cc.contentFocusIndex === 2) ? 2 : 1
                                                Behavior on color { ColorAnimation { duration: 130 } }

                                                Column {
                                                    anchors.centerIn: parent
                                                    spacing: 6
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: "󰒓"
                                                        color: openNetMouse.containsMouse ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20
                                                    }
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        width: 96; horizontalAlignment: Text.AlignHCenter
                                                        text: "Открыть попап"
                                                        color: openNetMouse.containsMouse ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; elide: Text.ElideRight
                                                    }
                                                }
                                                MouseArea { id: openNetMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cc.openAndClose(cc.networkPopup) }
                                            }
                                        }
                                    }
                                }

                                Text { text: "Wi-Fi сети"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; font.bold: true }

                                Column {
                                    width: parent.width; spacing: 6
                                    Item {
                                        width: parent.width
                                        readonly property int rows: Math.ceil((pageNetwork.cc.netWifiNetworks || []).length / wifiTiles.cols)
                                        height: rows * 84 + Math.max(0, rows - 1) * 10

                                        GridLayout {
                                            id: wifiTiles
                                            anchors.top: parent.top
                                            width: parent.width
                                            readonly property int tileW: 150
                                            readonly property int tileH: 84
                                            readonly property int gap: 10
                                            readonly property int cols: Math.max(1, Math.min((pageNetwork.cc.netWifiNetworks || []).length, Math.floor((width + gap) / (tileW + gap))))
                                            columns: cols
                                            columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                                            rowSpacing: gap

                                            Repeater {
                                                model: cc.netWifiNetworks
                                                delegate: Rectangle {
                                                    required property var modelData
                                                    required property int index
                                                    width: 150; height: 84; radius: 14
                                                    color: (modelData.inUse || netItemMouse.containsMouse) ? Theme.emphasis(modelData.inUse, false, netItemMouse.containsMouse) : Theme.surface1
                                                    border.color: (cc.navZone === "content" && cc.contentFocusIndex === index + 3) ? Theme.accent : Theme.surface1
                                                    border.width: (cc.navZone === "content" && cc.contentFocusIndex === index + 3) ? 2 : 1
                                                    Behavior on color { ColorAnimation { duration: 130 } }

                                                    Column {
                                                        anchors.centerIn: parent
                                                        spacing: 3
                                                        Text {
                                                            anchors.horizontalCenter: parent.horizontalCenter
                                                            text: cc.netSignalIcon(modelData.signal)
                                                            color: (modelData.inUse || netItemMouse.containsMouse) ? Theme.bg : Theme.green
                                                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18
                                                        }
                                                        Text {
                                                            anchors.horizontalCenter: parent.horizontalCenter
                                                            width: 132; horizontalAlignment: Text.AlignHCenter
                                                            text: modelData.ssid
                                                            color: (modelData.inUse || netItemMouse.containsMouse) ? Theme.bg : Theme.fg
                                                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; elide: Text.ElideRight
                                                        }
                                                        Text {
                                                            anchors.horizontalCenter: parent.horizontalCenter
                                                            width: 132; horizontalAlignment: Text.AlignHCenter
                                                            text: modelData.security && modelData.security !== "--" ? modelData.security : "Open"
                                                            color: (modelData.inUse || netItemMouse.containsMouse) ? Theme.bg : Theme.fgMuted
                                                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight
                                                        }
                                                        Text {
                                                            anchors.horizontalCenter: parent.horizontalCenter
                                                            width: 132; horizontalAlignment: Text.AlignHCenter
                                                            text: modelData.inUse ? "Подключено" : modelData.signal + "%"
                                                            color: (modelData.inUse || netItemMouse.containsMouse) ? Theme.bg : Theme.fgMuted
                                                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight
                                                        }
                                                    }
                                                    MouseArea {
                                                        id: netItemMouse
                                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (modelData.inUse) {
                                                                netActionProc.command = ["bash", "-lc", "nmcli device disconnect " + (cc.netDevice || "wlan0")]
                                                            } else {
                                                                var ssid = (modelData.ssid || "").replace(/'/g, "'\\''")
                                                                netActionProc.command = ["bash", "-lc", "nmcli dev wifi connect '" + ssid + "' || nm-connection-editor >/dev/null 2>&1 &"]
                                                            }
                                                            netActionProc.running = true
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        visible: cc.netWifiNetworks.length === 0
                                        text: cc.netScanning ? "Поиск сетей..." : "Сети не найдены"
                                        color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                                    }
                                }
                            }
                        }
