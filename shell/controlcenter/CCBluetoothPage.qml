pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

ColumnLayout {
    id: pageBluetooth
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageBluetooth
        groups: [[powerButton, scanButton, refreshButton], btList]
        listView: btList
    }
    anchors.fill: parent
                            spacing: 10

    // Высота контента для адаптивной высоты панели: шапка + статус + список устройств.
    readonly property real contentHeight: btHeader.implicitHeight + spacing + btStatus.implicitHeight + spacing + btList.contentHeight

                            RowLayout {
                                id: btHeader
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "󰂯"; color: Theme.accent; font.family: FontConfig.family; font.pixelSize: Math.round((16) * FontConfig.scale)}
                                Text { Layout.fillWidth: true; text: "Bluetooth"; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }
                                Flow {
                                    Layout.preferredWidth: 256
                                    Layout.preferredHeight: 58
                                    Layout.alignment: Qt.AlignRight
                                    spacing: 8

                                    Rectangle {
                                        id: powerButton
                                        function activate() { BluetoothService.togglePower() }
                                        width: 80; height: 58; radius: 14
                                        color: BluetoothService.powered ? Theme.accentButton(false) : (btPowerMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill)
                                        border.color: (pageBluetooth.cc.navZone === "content" && pageBluetooth.cc.currentPage === "bluetooth" && pageBluetooth.cc.contentFocusIndex === 0) ? Theme.accent2 : Theme.chipFillHover
                                        border.width: (pageBluetooth.cc.navZone === "content" && pageBluetooth.cc.currentPage === "bluetooth" && pageBluetooth.cc.contentFocusIndex === 0) ? 2 : 1
                                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                        Column {
                                            anchors.centerIn: parent; spacing: 4
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: BluetoothService.powered ? "󰂯" : "󰂲"; color: BluetoothService.powered ? Theme.accentInk : Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((18) * FontConfig.scale)}
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; width: 70; horizontalAlignment: Text.AlignHCenter; text: BluetoothService.powered ? I18n.t("Вкл", "On") : I18n.t("Выкл", "Off"); color: BluetoothService.powered ? Theme.accentInk : Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight }
                                        }
                                        MouseArea { id: btPowerMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: powerButton.activate() }
                                    }
                                    Rectangle {
                                        id: scanButton
                                        function activate() { BluetoothService.toggleScan() }
                                        width: 80; height: 58; radius: 14
                                        color: BluetoothService.scanning ? Theme.accentButton(false) : ((scanBtMouse.containsMouse && BluetoothService.powered) ? Theme.chipFillHover : Theme.chipFill)
                                        border.color: (pageBluetooth.cc.navZone === "content" && pageBluetooth.cc.currentPage === "bluetooth" && pageBluetooth.cc.contentFocusIndex === 1) ? Theme.accent2 : Theme.chipFillHover
                                        border.width: (pageBluetooth.cc.navZone === "content" && pageBluetooth.cc.currentPage === "bluetooth" && pageBluetooth.cc.contentFocusIndex === 1) ? 2 : 1
                                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                        Column {
                                            anchors.centerIn: parent; spacing: 4
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: BluetoothService.scanning ? "󰑓" : "󰂰"
                                                color: BluetoothService.scanning ? Theme.accentInk : ((scanBtMouse.containsMouse && BluetoothService.powered) ? Theme.fg : (BluetoothService.powered ? Theme.fg : Theme.fgMuted))
                                                font.family: FontConfig.family; font.pixelSize: Math.round((18) * FontConfig.scale)}
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter; width: 70; horizontalAlignment: Text.AlignHCenter
                                                text: BluetoothService.scanning ? I18n.t("Остановить", "Stop") : I18n.t("Поиск", "Scan")
                                                color: BluetoothService.scanning ? Theme.accentInk : ((scanBtMouse.containsMouse && BluetoothService.powered) ? Theme.fg : Theme.fgMuted)
                                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight
                                            }
                                        }
                                        MouseArea { id: scanBtMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: scanButton.activate() }
                                    }
                                    Rectangle {
                                        id: refreshButton
                                        function activate() { BluetoothService.refresh(); BluetoothService.refreshDevices() }
                                        width: 80; height: 58; radius: 14
                                        color: refreshBtMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                        border.color: (pageBluetooth.cc.navZone === "content" && pageBluetooth.cc.currentPage === "bluetooth" && pageBluetooth.cc.contentFocusIndex === 2) ? Theme.accent2 : Theme.chipFillHover
                                        border.width: (pageBluetooth.cc.navZone === "content" && pageBluetooth.cc.currentPage === "bluetooth" && pageBluetooth.cc.contentFocusIndex === 2) ? 2 : 1
                                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                        Column {
                                            anchors.centerIn: parent; spacing: 4
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰡦"; color: refreshBtMouse.containsMouse ? Theme.hoverAccent() : Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((18) * FontConfig.scale)}
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; width: 70; horizontalAlignment: Text.AlignHCenter; text: I18n.t("Обновить", "Refresh"); color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight }
                                        }
                                        MouseArea { id: refreshBtMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: refreshButton.activate() }
                                    }
                                }
                            }

                            Text {
                                id: btStatus
                                Layout.fillWidth: true
                                text: BluetoothService.statusMessage
                                color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); wrapMode: Text.WordWrap
                            }

                            ListView {
                                id: btList
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: 8
                                model: BluetoothService.devices || []

                                delegate: Item {
                                    id: deviceRow
                                    function activate() { modelData.connected ? BluetoothService.disconnect(modelData.mac) : BluetoothService.connect(modelData.mac) }
                                    required property var modelData
                                    required property int index
                                    width: ListView.view.width
                                    height: 76

                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 190
                                        height: 68
                                        radius: 14
                                        color: btRowMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                        property bool kbdFocused: pageBluetooth.cc.navZone === "content" && pageBluetooth.cc.currentPage === "bluetooth" && pageBluetooth.cc.contentFocusIndex === deviceRow.index + 3
                                        border.color: kbdFocused ? Theme.accent : (deviceRow.modelData.connected ? Theme.accent : Theme.chipFillHover)
                                        border.width: kbdFocused ? 2 : 1
                                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                                        Column {
                                            anchors.centerIn: parent; spacing: 2
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: deviceRow.modelData.iconGlyph || "󰂯"; color: deviceRow.modelData.connected ? Theme.accent : Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((16) * FontConfig.scale)}
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; width: 170; horizontalAlignment: Text.AlignHCenter; text: deviceRow.modelData.name || deviceRow.modelData.mac; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale); font.bold: true; elide: Text.ElideRight }
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; width: 170; horizontalAlignment: Text.AlignHCenter; text: (deviceRow.modelData.connected ? I18n.t("Подключено", "Connected") : (deviceRow.modelData.paired ? I18n.t("Сопряжено", "Paired") : I18n.t("Найдено", "Found"))) + (deviceRow.modelData.battery >= 0 ? " • " + deviceRow.modelData.battery + "%" : ""); color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight }
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; opacity: BluetoothService.busy ? 0.6 : 1; text: deviceRow.modelData.connected ? I18n.t("Отключить", "Disconnect") : (deviceRow.modelData.paired ? I18n.t("Подключить", "Connect") : I18n.t("Сопрячь", "Pair")); color: deviceRow.modelData.connected ? Theme.red : Theme.accent; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); font.bold: true }
                                        }
                                        MouseArea {
                                            id: btRowMouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: deviceRow.activate()
                                        }
                                    }
                                }

                                StatusMessage {
                                    anchors.centerIn: parent
                                    visible: !BluetoothService.available || (BluetoothService.powered && (BluetoothService.devices || []).length === 0)
                                    kind: BluetoothService.scanning ? "info" : "empty"
                                    icon: BluetoothService.scanning ? "" : "󰂲"
                                    title: !BluetoothService.available ? I18n.t("Bluetooth недоступен", "Bluetooth unavailable") : (BluetoothService.scanning ? I18n.t("Идёт поиск устройств…", "Scanning for devices…") : I18n.t("Нет устройств", "No devices"))
                                    hint: BluetoothService.available && !BluetoothService.scanning ? I18n.t("Включите адаптер или запустите поиск", "Enable the adapter or start scanning") : ""
                                }
                            }
                        }

