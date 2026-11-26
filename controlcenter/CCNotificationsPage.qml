import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

ColumnLayout {
    property var cc: null
    anchors.fill: parent
    visible: cc && cc.currentPage === "notifications"
                            spacing: 10

                            Item {
                                Layout.fillWidth: true
                                readonly property int rows: Math.ceil(2 / tiles.cols)
                                Layout.preferredHeight: rows * 62 + Math.max(0, rows - 1) * 10

                                GridLayout {
                                    id: tiles
                                    anchors.top: parent.top
                                    width: parent.width
                                    readonly property int minTileW: 112
                                    readonly property int tileH: 62
                                    readonly property int gap: 10
                                    readonly property int cols: Math.max(1, Math.min(2, Math.floor((width + gap) / (minTileW + gap))))
                                    readonly property real tileW: (width - (cols - 1) * gap) / cols
                                    columns: cols
                                    columnSpacing: gap
                                    rowSpacing: gap

                                    Item {
                                        Layout.preferredWidth: tiles.tileW
                                        Layout.preferredHeight: tiles.tileH
                                        Rectangle {
                                            width: tiles.tileW; height: tiles.tileH; radius: 14
                                            color: NotificationService.dnd ? Theme.accent : (dndMouse.containsMouse ? Theme.surface1 : Theme.surface)
                                            border.color: (cc.navZone === "content" && cc.currentPage === "notifications" && cc.contentFocusIndex === 0) ? Theme.accent : Theme.surface1
                                            border.width: (cc.navZone === "content" && cc.currentPage === "notifications" && cc.contentFocusIndex === 0) ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: 150 } }
                                            Behavior on border.color { ColorAnimation { duration: 150 } }
                                            Column {
                                                visible: tiles.tileW < 150
                                                anchors.centerIn: parent; spacing: 4
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: NotificationService.dnd ? "󰂛" : "󰂚"; color: NotificationService.dnd || dndMouse.containsMouse ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; width: 100; horizontalAlignment: Text.AlignHCenter; text: NotificationService.dnd ? "DND: вкл" : "DND: выкл"; color: NotificationService.dnd || dndMouse.containsMouse ? Theme.bg : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight }
                                            }
                                            Row {
                                                visible: tiles.tileW >= 150
                                                anchors.fill: parent
                                                anchors.leftMargin: 12; anchors.rightMargin: 12
                                                spacing: 8
                                                Text { anchors.verticalCenter: parent.verticalCenter; width: 24; text: NotificationService.dnd ? "󰂛" : "󰂚"; color: NotificationService.dnd || dndMouse.containsMouse ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 24 }
                                                Text { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 32; text: NotificationService.dnd ? "DND: вкл" : "DND: выкл"; color: NotificationService.dnd || dndMouse.containsMouse ? Theme.bg : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; elide: Text.ElideRight }
                                            }
                                            MouseArea { id: dndMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NotificationService.toggleDnd() }
                                        }
                                    }
                                    Item {
                                        Layout.preferredWidth: tiles.tileW
                                        Layout.preferredHeight: tiles.tileH
                                        Rectangle {
                                            width: tiles.tileW; height: tiles.tileH; radius: 14
                                            color: clearAllMouse.containsMouse ? Theme.surface1 : Theme.surface
                                            border.color: (cc.navZone === "content" && cc.currentPage === "notifications" && cc.contentFocusIndex === 1) ? Theme.accent : Theme.surface1
                                            border.width: (cc.navZone === "content" && cc.currentPage === "notifications" && cc.contentFocusIndex === 1) ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: 150 } }
                                            Behavior on border.color { ColorAnimation { duration: 150 } }
                                            Column {
                                                visible: tiles.tileW < 150
                                                anchors.centerIn: parent; spacing: 4
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰆴"; color: clearAllMouse.containsMouse ? Theme.red : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; width: 100; horizontalAlignment: Text.AlignHCenter; text: "Очистить всё"; color: clearAllMouse.containsMouse ? Theme.red : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight }
                                            }
                                            Row {
                                                visible: tiles.tileW >= 150
                                                anchors.fill: parent
                                                anchors.leftMargin: 12; anchors.rightMargin: 12
                                                spacing: 8
                                                Text { anchors.verticalCenter: parent.verticalCenter; width: 24; text: "󰆴"; color: clearAllMouse.containsMouse ? Theme.red : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 24 }
                                                Text { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 32; text: "Очистить всё"; color: clearAllMouse.containsMouse ? Theme.red : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; elide: Text.ElideRight }
                                            }
                                            MouseArea { id: clearAllMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NotificationService.dismissAll() }
                                        }
                                    }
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
                                        Item {
                                            id: actionWrap
                                            width: parent.width
                                            readonly property var actions: modelData.actions || []
                                            readonly property int rows: Math.ceil(actionWrap.actions.length / actionTiles.cols)
                                            height: rows * 32 + Math.max(0, rows - 1) * 10
                                            visible: actionWrap.actions.length > 0

                                            GridLayout {
                                                id: actionTiles
                                                anchors.top: parent.top
                                                width: parent.width
                                                readonly property int minTileW: 84
                                                readonly property int tileH: 32
                                                readonly property int gap: 10
                                                readonly property int cols: Math.max(1, Math.min(actionWrap.actions.length, Math.floor((width + gap) / (minTileW + gap))))
                                                readonly property real tileW: (width - (cols - 1) * gap) / cols
                                                columns: cols
                                                columnSpacing: gap
                                                rowSpacing: gap

                                                Repeater {
                                                    model: modelData.actions || []
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        width: actionTiles.tileW
                                                        height: actionTiles.tileH
                                                        radius: 14
                                                        color: aMouse.containsMouse ? Theme.accent : Theme.surface1
                                                        border.color: Theme.surface1; border.width: 1
                                                        Behavior on color { ColorAnimation { duration: 140 } }
                                                        Text { id: aText; visible: actionTiles.tileW < 150; anchors.centerIn: parent; width: 72; horizontalAlignment: Text.AlignHCenter; text: modelData.text || modelData.identifier || "Action"; color: aMouse.containsMouse ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight }
                                                        Text { visible: actionTiles.tileW >= 150; anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 12; anchors.rightMargin: 12; horizontalAlignment: Text.AlignLeft; text: modelData.text || modelData.identifier || "Action"; color: aMouse.containsMouse ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; elide: Text.ElideRight }
                                                        MouseArea { id: aMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NotificationService.invokeAction(notifId, modelData.identifier) }
                                                    }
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

