import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

ColumnLayout {
    property var cc: null
    anchors.fill: parent
    visible: cc && cc.currentPage === "bluetooth"
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "󰂯"; color: Theme.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
                                Text { Layout.fillWidth: true; text: "Bluetooth"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; font.bold: true }
                                Rectangle {
                                    width: 120; height: 32; radius: 10
                                    color: BluetoothService.powered ? Theme.accent : Theme.surface
                                    border.color: (cc.navZone === "content" && cc.currentPage === "bluetooth" && cc.contentFocusIndex === 0) ? Theme.accent2 : Theme.surface1
                                    border.width: (cc.navZone === "content" && cc.currentPage === "bluetooth" && cc.contentFocusIndex === 0) ? 2 : 1
                                    Text { anchors.centerIn: parent; text: BluetoothService.powered ? "Вкл" : "Выкл"; color: BluetoothService.powered ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; font.bold: true }
                                    MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: BluetoothService.togglePower() }
                                }
                                Rectangle {
                                    width: 110; height: 32; radius: 10
                                    color: refreshBtMouse.containsMouse ? Theme.surface1 : Theme.surface
                                    border.color: (cc.navZone === "content" && cc.currentPage === "bluetooth" && cc.contentFocusIndex === 1) ? Theme.accent2 : Theme.surface1
                                    border.width: (cc.navZone === "content" && cc.currentPage === "bluetooth" && cc.contentFocusIndex === 1) ? 2 : 1
                                    Text { anchors.centerIn: parent; text: "Обновить"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11 }
                                    MouseArea { id: refreshBtMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { BluetoothService.refresh(); BluetoothService.refreshDevices() } }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: BluetoothService.statusMessage
                                color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; wrapMode: Text.WordWrap
                            }

                            ListView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: 8
                                model: BluetoothService.devices || []

                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    width: ListView.view.width
                                    height: 56
                                    radius: 10
                                    color: btRowMouse.containsMouse ? Theme.surface1 : Theme.surface
                                    property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "bluetooth" && cc.contentFocusIndex === index + 2
                                    border.color: kbdFocused ? Theme.accent : (modelData.connected ? Theme.accent : Theme.surface1)
                                    border.width: kbdFocused ? 2 : 1

                                    RowLayout {
                                        anchors.fill: parent; anchors.margins: 10; spacing: 10
                                        Text { text: modelData.iconGlyph || "󰂯"; color: modelData.connected ? Theme.accent : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
                                        ColumnLayout {
                                            Layout.fillWidth: true; spacing: 2
                                            Text { Layout.fillWidth: true; text: modelData.name || modelData.mac; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                            Text { Layout.fillWidth: true; text: (modelData.connected ? "Подключено" : (modelData.paired ? "Сопряжено" : "Найдено")) + (modelData.battery >= 0 ? " • " + modelData.battery + "%" : ""); color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight }
                                        }
                                        Rectangle {
                                            width: 96; height: 30; radius: 8
                                            color: modelData.connected ? Theme.red : Theme.accent
                                            opacity: BluetoothService.busy ? 0.6 : 1
                                            Text { anchors.centerIn: parent; text: modelData.connected ? "Отключить" : "Подключить"; color: Theme.bg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true }
                                        }
                                    }
                                    MouseArea {
                                        id: btRowMouse
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: modelData.connected ? BluetoothService.disconnect(modelData.mac) : BluetoothService.connect(modelData.mac)
                                    }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !BluetoothService.available || (BluetoothService.powered && (BluetoothService.devices || []).length === 0)
                                    text: !BluetoothService.available ? "Bluetooth недоступен" : "Нет устройств"
                                    color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                                }
                            }
                        }

