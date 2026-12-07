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
                            transform: Translate {
                                y: cc.currentPage === "network" ? 0 : 10
                                Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            }
                            Behavior on opacity { NumberAnimation { duration: cc.currentPage === "network" ? 200 : 120; easing.type: Easing.OutCubic } }
                            clip: true
                            contentWidth: width
                            contentHeight: netCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: netCol
                                width: parent.width
                                spacing: 12

                                Rectangle {
                                    width: parent.width; radius: 12; color: Theme.chipFill
                                    implicitHeight: netStatusCol.implicitHeight + 24
                                    border.color: (cc.navZone === "content" && cc.contentFocusIndex === 0) ? Theme.accent : "transparent"
                                    border.width: (cc.navZone === "content" && cc.contentFocusIndex === 0) ? 1 : 0
                                    Column {
                                        id: netStatusCol
                                        anchors.fill: parent; anchors.margins: 12; spacing: 6
                                        Row {
                                            width: parent.width; spacing: 10
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: cc.netConnType === "none" ? "󰖪" : (cc.netConnType === "ethernet" ? "󰈀" : cc.netSignalIcon(cc.netSignal))
                                                color: cc.netConnType === "none" ? Theme.red : Theme.green
                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 22
                                            }
                                            Column {
                                                width: parent.width - 104; spacing: 2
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
                                            Rectangle {
                                                id: openNetBtn
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 28; height: 28; radius: 8
                                                readonly property bool kbFocus: cc.navZone === "content" && cc.contentFocusIndex === 1
                                                color: Theme.emphasis(false, openNetBtn.kbFocus, openNetMouse.containsMouse)
                                                border.color: openNetBtn.kbFocus ? Theme.accent : Theme.chipFillHover
                                                border.width: openNetBtn.kbFocus ? 2 : 1
                                                Behavior on color { ColorAnimation { duration: 130 } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "󰒓"
                                                    color: (openNetBtn.kbFocus || openNetMouse.containsMouse) ? Theme.bg : Theme.fg
                                                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
                                                }
                                                MouseArea { id: openNetMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cc.openAndClose(cc.networkPopup) }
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

                                Text { text: "Wi-Fi сети"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; font.bold: true }

                                Column {
                                    width: parent.width; spacing: 12

                                    CCTileGrid {
                                        id: wifiTiles
                                        width: parent.width
                                        minTileWidth: 150
                                        tileHeight: 84
                                        spacing: 12
                                        maxColumns: 3
                                        shrinkToCount: false
                                        model: cc.netWifiNetworks

                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            Layout.preferredWidth: wifiTiles.tileWidth
                                            Layout.preferredHeight: wifiTiles.tileHeight
                                            radius: 14
                                            color: (modelData.inUse || netItemMouse.containsMouse) ? Theme.emphasis(modelData.inUse, false, netItemMouse.containsMouse) : Theme.chipFillHover
                                            border.color: (cc.navZone === "content" && cc.contentFocusIndex === index + 2) ? Theme.accent : Theme.chipFillHover
                                            border.width: (cc.navZone === "content" && cc.contentFocusIndex === index + 2) ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: 130 } }

                                            Column {
                                                anchors.centerIn: parent
                                                width: parent.width - 24
                                                spacing: 3
                                                Text {
                                                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                                                    text: cc.netSignalIcon(modelData.signal)
                                                    color: (modelData.inUse || netItemMouse.containsMouse) ? Theme.bg : Theme.green
                                                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18
                                                }
                                                Text {
                                                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                                                    text: modelData.ssid
                                                    color: (modelData.inUse || netItemMouse.containsMouse) ? Theme.bg : Theme.fg
                                                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; elide: Text.ElideRight
                                                }
                                                Text {
                                                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                                                    text: modelData.security && modelData.security !== "--" ? modelData.security : "Open"
                                                    color: (modelData.inUse || netItemMouse.containsMouse) ? Theme.bg : Theme.fgMuted
                                                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight
                                                }
                                                Text {
                                                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                                                    text: modelData.inUse ? "Подключено · " + modelData.signal + "%" : modelData.signal + "%"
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
                                    Text {
                                        width: parent.width; horizontalAlignment: Text.AlignHCenter
                                        visible: cc.netWifiNetworks.length === 0
                                        text: cc.netScanning ? "Поиск сетей..." : "Сети не найдены"
                                        color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                                    }
                                }
                            }
                        }
