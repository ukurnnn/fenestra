pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageNetwork
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageNetwork
        groups: [[statusCard], [openNetBtn], [hiddenNetBtn], wifiTiles]
    }
                            anchors.fill: parent
                            clip: true
                            contentWidth: width
                            contentHeight: netCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: netCol
                                width: parent.width
                                spacing: 12

                                Rectangle {
                                    id: statusCard
                                    function activate() { pageNetwork.cc.refreshNetwork() }
                                    width: parent.width; radius: 12; color: Theme.chipFill
                                    implicitHeight: netStatusCol.implicitHeight + 24
                                    border.color: (pageNetwork.cc.navZone === "content" && pageNetwork.cc.contentFocusIndex === 0) ? Theme.accent : "transparent"
                                    border.width: (pageNetwork.cc.navZone === "content" && pageNetwork.cc.contentFocusIndex === 0) ? 1 : 0
                                    Column {
                                        id: netStatusCol
                                        anchors.fill: parent; anchors.margins: 12; spacing: 6
                                        RowLayout {
                                            width: parent.width; spacing: 10
                                            Text {
                                                Layout.alignment: Qt.AlignVCenter
                                                text: pageNetwork.cc.netActionBusy ? "󰑓" : (pageNetwork.cc.netConnType === "none" ? "󰖪" : (pageNetwork.cc.netConnType === "ethernet" ? "󰈀" : pageNetwork.cc.netSignalIcon(pageNetwork.cc.netSignal)))
                                                color: pageNetwork.cc.netConnType === "none" ? Theme.red : Theme.green
                                                font.family: FontConfig.family; font.pixelSize: Math.round((22) * FontConfig.scale)}
                                            Column {
                                                Layout.fillWidth: true
                                                Layout.minimumWidth: 0
                                                spacing: 2
                                                Text {
                                                    width: parent.width
                                                    text: pageNetwork.cc.netConnType === "none" ? I18n.t("Нет подключения", "Offline") : (pageNetwork.cc.netConnType === "ethernet" ? "Ethernet" : (pageNetwork.cc.netSsid !== "" ? pageNetwork.cc.netSsid : "Wi-Fi"))
                                                    color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true; elide: Text.ElideRight
                                                }
                                                Text {
                                                    width: parent.width
                                                    text: {
                                                        if (pageNetwork.cc.netConnType === "none") return I18n.t("Устройство не подключено", "Device disconnected")
                                                        var parts = []
                                                        if (pageNetwork.cc.netDevice !== "") parts.push(pageNetwork.cc.netDevice)
                                                        if (pageNetwork.cc.netIpAddr !== "") parts.push(pageNetwork.cc.netIpAddr)
                                                        if (pageNetwork.cc.netConnType === "wifi" && pageNetwork.cc.netSignal >= 0) parts.push(pageNetwork.cc.netSignal + "%")
                                                        return parts.join("  ·  ")
                                                    }
                                                    color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); elide: Text.ElideRight
                                                }
                                                Text {
                                                    width: parent.width
                                                    visible: pageNetwork.cc.netActionBusy || pageNetwork.cc.netActionError !== ""
                                                    text: pageNetwork.cc.netActionBusy ? pageNetwork.cc.netPendingText() : pageNetwork.cc.netActionError
                                                    color: pageNetwork.cc.netActionBusy ? Theme.accent : Theme.red
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); elide: Text.ElideRight
                                                }
                                            }
                                            Rectangle {
                                                id: forgetNetBtn
                                                Layout.alignment: Qt.AlignVCenter
                                                Layout.preferredWidth: 72
                                                Layout.preferredHeight: 26
                                                radius: 8
                                                visible: pageNetwork.cc.netConnType === "wifi" && pageNetwork.cc.netSsid !== "" && !pageNetwork.cc.netActionBusy
                                                color: forgetNetMouse.containsMouse ? (Theme.glassEnabled ? Theme.glassTint(Theme.red, 0.52) : Theme.red) : Theme.chipFillHover
                                                border.color: Theme.chipFillHover
                                                border.width: 1
                                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: I18n.t("Забыть", "Forget")
                                                    color: forgetNetMouse.containsMouse ? Theme.accentInk : Theme.fgMuted
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                MouseArea {
                                                    id: forgetNetMouse
                                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: pageNetwork.cc.forgetCurrentNetwork()
                                                }
                                            }
                                            Rectangle {
                                                id: openNetBtn
                                                function activate() { pageNetwork.cc.openAndClose(pageNetwork.cc.networkPopup) }
                                                Layout.alignment: Qt.AlignVCenter
                                                Layout.preferredWidth: 28
                                                Layout.preferredHeight: 28
                                                radius: 8
                                                readonly property bool kbFocus: pageNetwork.cc.navZone === "content" && pageNetwork.cc.contentFocusIndex === 1
                                                color: Theme.emphasis(false, openNetBtn.kbFocus, openNetMouse.containsMouse)
                                                border.color: openNetBtn.kbFocus ? Theme.accent : Theme.chipFillHover
                                                border.width: openNetBtn.kbFocus ? 2 : 1
                                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "󰒓"
                                                    color: (openNetBtn.kbFocus || openNetMouse.containsMouse) ? Theme.accentInk : Theme.fg
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                                MouseArea { id: openNetMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: openNetBtn.activate() }
                                            }
                                            Text {
                                                Layout.alignment: Qt.AlignVCenter
                                                text: (pageNetwork.cc.netScanning || pageNetwork.cc.netActionBusy) ? "󰑓" : "󰑐"
                                                color: netRefreshMouse.containsMouse ? Theme.hoverAccent() : Theme.fgMuted
                                                font.family: FontConfig.family; font.pixelSize: Math.round((16) * FontConfig.scale)
                                                MouseArea { id: netRefreshMouse; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: statusCard.activate() }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width; radius: 12; color: Theme.chipFill
                                    border.color: Theme.red; border.width: 1
                                    visible: pageNetwork.cc.netActionError !== ""
                                    implicitHeight: netErrRow.implicitHeight + 20
                                    RowLayout {
                                        id: netErrRow
                                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                                        Text {
                                            text: "󰅙"; color: Theme.red
                                            font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                        Text {
                                            Layout.fillWidth: true
                                            text: pageNetwork.cc.netActionError; color: Theme.red
                                            font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                                            wrapMode: Text.WordWrap
                                        }
                                        Text {
                                            text: "󰅖"; color: Theme.fgMuted
                                            font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
                                            MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: pageNetwork.cc.netActionError = "" }
                                        }
                                    }
                                }

                                RowLayout {
                                    width: parent.width
                                    spacing: 8
                                    Text {
                                        Layout.fillWidth: true
                                        text: I18n.t("Wi-Fi сети", "Wi-Fi networks"); color: Theme.fg
                                        font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true
                                    }
                                    Rectangle {
                                        id: hiddenNetBtn
                                        function activate() { pageNetwork.cc.openWifiDialog("hidden", "") }
                                        Layout.preferredWidth: hiddenNetLabel.implicitWidth + 20
                                        Layout.preferredHeight: 26
                                        radius: 8
                                        color: hiddenNetMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                        border.color: pageNetwork.cc.navZone === "content" && pageNetwork.cc.contentFocusIndex === 2 ? Theme.accent : Theme.chipFillHover; border.width: 1
                                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                        Text {
                                            id: hiddenNetLabel
                                            anchors.centerIn: parent
                                            text: I18n.t("Скрытая сеть", "Hidden network")
                                            color: hiddenNetMouse.containsMouse ? Theme.fg : Theme.fgMuted
                                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                        MouseArea {
                                            id: hiddenNetMouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: hiddenNetBtn.activate()
                                        }
                                    }
                                }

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
                                        model: pageNetwork.cc.netWifiNetworks

                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            id: networkTile
                                            function activate() { pageNetwork.cc.activateNetwork(modelData) }
                                            Layout.preferredWidth: wifiTiles.tileWidth
                                            Layout.preferredHeight: wifiTiles.tileHeight
                                            radius: 14
                                            color: (modelData.inUse || netItemMouse.containsMouse) ? Theme.emphasis(modelData.inUse, false, netItemMouse.containsMouse) : Theme.chipFillHover
                                            border.color: (pageNetwork.cc.navZone === "content" && pageNetwork.cc.contentFocusIndex === index + 3) ? Theme.accent : Theme.chipFillHover
                                            border.width: (pageNetwork.cc.navZone === "content" && pageNetwork.cc.contentFocusIndex === index + 3) ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                                            Column {
                                                anchors.centerIn: parent
                                                width: parent.width - 24
                                                spacing: 3
                                                readonly property bool pendingConnect: pageNetwork.cc.netActionBusy && pageNetwork.cc.netPendingSsid === networkTile.modelData.ssid && (pageNetwork.cc.netPendingAction === "connect" || pageNetwork.cc.netPendingAction === "up")
                                                readonly property bool pendingDisconnect: pageNetwork.cc.netActionBusy && pageNetwork.cc.netPendingSsid === networkTile.modelData.ssid && pageNetwork.cc.netPendingAction === "disconnect"
                                                Text {
                                                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                                                    text: (parent.pendingConnect || parent.pendingDisconnect) ? "󰑓" : pageNetwork.cc.netSignalIcon(networkTile.modelData.signal)
                                                    color: (networkTile.modelData.inUse || netItemMouse.containsMouse) ? Theme.accentInk : Theme.green
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((18) * FontConfig.scale)}
                                                Text {
                                                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                                                    text: networkTile.modelData.ssid
                                                    color: (networkTile.modelData.inUse || netItemMouse.containsMouse) ? Theme.accentInk : Theme.fg
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale); elide: Text.ElideRight
                                                }
                                                Text {
                                                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                                                    text: networkTile.modelData.security && networkTile.modelData.security !== "--" ? networkTile.modelData.security : I18n.t("Открытая", "Open")
                                                    color: (networkTile.modelData.inUse || netItemMouse.containsMouse) ? Theme.accentInk : Theme.fgMuted
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight
                                                }
                                                Text {
                                                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                                                    text: parent.pendingConnect ? I18n.t("Подключение…", "Connecting…") : (parent.pendingDisconnect ? I18n.t("Отключение…", "Disconnecting…") : (networkTile.modelData.inUse ? I18n.t("Подключено · ", "Connected · ") + networkTile.modelData.signal + "%" : networkTile.modelData.signal + "%"))
                                                    color: (networkTile.modelData.inUse || netItemMouse.containsMouse) ? Theme.accentInk : Theme.fgMuted
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight
                                                }
                                            }
                                            MouseArea {
                                                id: netItemMouse
                                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: networkTile.activate()
                                            }
                                        }
                                    }
                                    StatusMessage {
                                        width: parent.width
                                        visible: pageNetwork.cc.netWifiNetworks.length === 0
                                        kind: pageNetwork.cc.netScanning ? "info" : "empty"
                                        icon: pageNetwork.cc.netScanning ? "" : "󰖪"
                                        title: pageNetwork.cc.netScanning ? I18n.t("Поиск сетей…", "Scanning for networks…") : I18n.t("Сети не найдены", "No networks found")
                                    }
                                }
                            }
                        }
