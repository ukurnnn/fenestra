import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

ColumnLayout {
    property var cc: null
    anchors.fill: parent
    visible: cc && cc.currentPage === "notifications"
                            spacing: 10

                            Row {
                                Layout.fillWidth: true
                                spacing: 8
                                Rectangle {
                                    width: 150; height: 36; radius: 10
                                    color: NotificationService.dnd ? Theme.red : Theme.surface
                                    border.color: (cc.navZone === "content" && cc.currentPage === "notifications" && cc.contentFocusIndex === 0) ? Theme.accent : Theme.surface1
                                    border.width: (cc.navZone === "content" && cc.currentPage === "notifications" && cc.contentFocusIndex === 0) ? 2 : 1
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                    Behavior on border.color { ColorAnimation { duration: 150 } }
                                    Text { anchors.centerIn: parent; text: NotificationService.dnd ? "󰂛 DND: вкл" : "󰂚 DND: выкл"; color: NotificationService.dnd ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                                    MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NotificationService.toggleDnd() }
                                }
                                Rectangle {
                                    width: 150; height: 36; radius: 10
                                    color: clearAllMouse.containsMouse ? Theme.surface1 : Theme.surface
                                    border.color: (cc.navZone === "content" && cc.currentPage === "notifications" && cc.contentFocusIndex === 1) ? Theme.accent : Theme.surface1
                                    border.width: (cc.navZone === "content" && cc.currentPage === "notifications" && cc.contentFocusIndex === 1) ? 2 : 1
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                    Behavior on border.color { ColorAnimation { duration: 150 } }
                                    Text { anchors.centerIn: parent; text: "󰆴 Очистить всё"; color: clearAllMouse.containsMouse ? Theme.red : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                                    MouseArea { id: clearAllMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NotificationService.dismissAll() }
                                }
                            }

                            ListView {
                                id: notifList
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: 8
                                model: NotificationService.history

                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    property int notifId: modelData.id
                                    width: notifList.width
                                    height: nContent.implicitHeight + 20
                                    radius: 10
                                    color: Theme.surface
                                    property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "notifications" && cc.contentFocusIndex === index + 2
                                    border.color: kbdFocused ? Theme.accent : (modelData.urgency === 2 ? Theme.red : "transparent")
                                    border.width: kbdFocused ? 2 : (modelData.urgency === 2 ? 1 : 0)

                                    Column {
                                        id: nContent
                                        anchors.fill: parent; anchors.margins: 10; spacing: 6
                                        RowLayout {
                                            width: parent.width; spacing: 6
                                            Text { Layout.fillWidth: true; text: (modelData.appName || "") + ((modelData.count || 1) > 1 ? " • " + modelData.count : ""); color: Theme.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; font.bold: true; elide: Text.ElideRight }
                                            Text { text: "очистить"; color: clearAppMouse.containsMouse ? Theme.red : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 9; MouseArea { id: clearAppMouse; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NotificationService.dismissApp(modelData.appName) } }
                                            Text { text: "󰅖"; color: nCloseMouse.containsMouse ? Theme.red : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; MouseArea { id: nCloseMouse; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NotificationService.dismiss(notifId) } }
                                        }
                                        Text { width: parent.width; visible: (modelData.summary || "") !== ""; text: modelData.summary || ""; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; font.bold: true; elide: Text.ElideRight }
                                        Text { width: parent.width; visible: (modelData.body || "") !== ""; text: modelData.body || ""; color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; wrapMode: Text.WordWrap; maximumLineCount: 4; elide: Text.ElideRight }
                                        Flow {
                                            width: parent.width; spacing: 6; visible: (modelData.actions || []).length > 0
                                            Repeater {
                                                model: modelData.actions || []
                                                delegate: Rectangle {
                                                    required property var modelData
                                                    radius: 8; height: 24; width: Math.max(40, aText.implicitWidth + 14)
                                                    color: aMouse.containsMouse ? Theme.accent : Theme.surface1
                                                    border.color: Theme.surface1; border.width: 1
                                                    Text { id: aText; anchors.centerIn: parent; text: modelData.text || modelData.identifier || "Action"; color: aMouse.containsMouse ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                                                    MouseArea { id: aMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NotificationService.invokeAction(notifId, modelData.identifier) }
                                                }
                                            }
                                        }
                                    }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: (NotificationService.history ? NotificationService.history.length : 0) === 0
                                    text: "Нет уведомлений"
                                    color: Theme.fgMuted
                                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13
                                }
                            }
                        }

