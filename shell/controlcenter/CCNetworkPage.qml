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
                                                    visible: pageNetwork.cc.netActionBusy
                                                    text: pageNetwork.cc.netPendingText()
                                                    color: pageNetwork.cc.netActionBusy ? Theme.accent : Theme.red
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); elide: Text.ElideRight
                                                }
                                            }
                                            Rectangle {
                                                id: forgetNetBtn
                                                Layout.alignment: Qt.AlignVCenter
                                                Layout.preferredWidth: forgetLabel.implicitWidth + 18
                                                Layout.preferredHeight: Math.max(30, forgetLabel.implicitHeight + 10)
                                                radius: 8
                                                visible: pageNetwork.cc.netConnType === "wifi" && pageNetwork.cc.netSsid !== "" && !pageNetwork.cc.netActionBusy
                                                color: forgetNetMouse.containsMouse ? (Theme.glassEnabled ? Theme.glassTint(Theme.red, 0.52) : Theme.red) : Theme.chipFillHover
                                                border.color: Theme.chipFillHover
                                                border.width: 1
                                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                                Text {
                                                    anchors.centerIn: parent
                                                    id: forgetLabel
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
                                                Layout.preferredWidth: Math.max(34, 28 * FontConfig.scale)
                                                Layout.preferredHeight: Math.max(34, 28 * FontConfig.scale)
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
                                        Layout.preferredHeight: Math.max(30, hiddenNetLabel.implicitHeight + 10)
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
                                        tileHeight: Math.max(56, 52 * FontConfig.scale)
                                        spacing: 6
                                        maxColumns: 1
                                        shrinkToCount: false
                                        model: pageNetwork.cc.netWifiNetworks

                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            id: networkTile
                                            objectName: "cc-wifi-network-" + index
                                            function activate() { pageNetwork.cc.activateNetwork(modelData) }
                                            Layout.preferredWidth: wifiTiles.tileWidth
                                            Layout.preferredHeight: wifiTiles.tileHeight
                                            radius: Theme.tileRadius
                                            readonly property bool connected: modelData.inUse
                                            readonly property bool focusedRow: pageNetwork.gridNavigation.isFocused(wifiTiles, index)
                                            readonly property bool pendingConnect: pageNetwork.cc.netActionBusy && pageNetwork.cc.netPendingSsid === modelData.ssid && (pageNetwork.cc.netPendingAction === "connect" || pageNetwork.cc.netPendingAction === "up")
                                            readonly property bool pendingDisconnect: pageNetwork.cc.netActionBusy && pageNetwork.cc.netPendingSsid === modelData.ssid && pageNetwork.cc.netPendingAction === "disconnect"
                                            color: Theme.tileFill(connected, netItemMouse.containsMouse)
                                            readonly property color ink: Theme.tileInk(connected, netItemMouse.containsMouse, false, color)
                                            readonly property color detailInk: Theme.tileInk(connected, netItemMouse.containsMouse, true, color)
                                            border.color: focusedRow ? Theme.controlFocusInk(color, ink) : connected ? Theme.accent : Theme.chipFillHover
                                            border.width: focusedRow ? Theme.focusWidth : (Theme.materialActive ? 0 : 1)
                                            Accessible.role: Accessible.Button
                                            Accessible.name: modelData.ssid
                                            Accessible.description: networkStatus.text
                                            Accessible.onPressAction: networkTile.activate()
                                            Behavior on color { enabled: !Theme.glassEnabled; ColorAnimation { duration: Theme.motionFeedback } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.margins: 10
                                                spacing: 10
                                                Text {
                                                    text: (networkTile.pendingConnect || networkTile.pendingDisconnect) ? "󰑓" : pageNetwork.cc.netSignalIcon(networkTile.modelData.signal)
                                                    color: networkTile.ink
                                                    font.family: FontConfig.family; font.pixelSize: Math.round(20 * FontConfig.scale)
                                                }
                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    Layout.minimumWidth: 0
                                                    spacing: 3
                                                    Text {
                                                        Layout.fillWidth: true; Layout.minimumWidth: 0
                                                        text: networkTile.modelData.ssid
                                                        textFormat: Text.PlainText
                                                        color: networkTile.ink
                                                        font.family: FontConfig.family; font.pixelSize: Math.round(13 * FontConfig.scale)
                                                        font.bold: true; elide: Text.ElideRight
                                                    }
                                                    Text {
                                                        Layout.fillWidth: true; Layout.minimumWidth: 0
                                                        text: networkTile.modelData.security && networkTile.modelData.security !== "--" ? networkTile.modelData.security : I18n.t("Открытая сеть", "Open network")
                                                        textFormat: Text.PlainText
                                                        color: networkTile.detailInk
                                                        font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale); elide: Text.ElideRight
                                                    }
                                                }
                                                Text {
                                                    id: networkStatus
                                                    Layout.maximumWidth: networkTile.width * 0.4
                                                    text: networkTile.pendingConnect ? I18n.t("Подключение…", "Connecting…") : networkTile.pendingDisconnect ? I18n.t("Отключение…", "Disconnecting…") : networkTile.connected ? I18n.t("Подключено", "Connected") : ""
                                                    visible: !!text
                                                    color: networkTile.ink
                                                    font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                                                    wrapMode: Text.Wrap
                                                    horizontalAlignment: Text.AlignRight
                                                }
                                                Text {
                                                    visible: !networkTile.pendingConnect && !networkTile.pendingDisconnect && networkTile.modelData.signal >= 0
                                                    text: networkTile.modelData.signal + "%"
                                                    color: networkTile.detailInk
                                                    font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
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
                                        hint: pageNetwork.cc.netScanning ? "" : I18n.t("Проверьте Wi-Fi или повторите поиск.", "Check Wi-Fi or refresh to scan again.")
                                    }
                                }
                            }
                        }
