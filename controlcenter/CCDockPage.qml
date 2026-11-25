pragma ComponentBehavior: Bound
import QtQuick
import ".."

Flickable {
    id: dockPage
    property var cc: null
    readonly property var appRows: (DockConfig.availableApps || []).slice(0, Math.min(8, DockConfig.availableApps.length))

    anchors.fill: parent
    opacity: cc && cc.currentPage === "dock" ? 1 : 0
    visible: opacity > 0
    transform: Translate { x: dockPage.cc && dockPage.cc.currentPage === "dock" ? 0 : 12 }
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }
    clip: true
    contentWidth: width
    contentHeight: dockCol.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: dockCol
        width: parent.width
        spacing: 14

        Text {
            text: "Док"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 14
            font.bold: true
        }

        Rectangle {
            width: parent.width
            height: 44
            radius: 10
            property bool kbdFocused: dockPage.cc && dockPage.cc.navZone === "content" && dockPage.cc.currentPage === "dock" && dockPage.cc.contentFocusIndex === 0
            color: DockConfig.enabled ? Theme.accent : Theme.surface
            border.color: kbdFocused ? Theme.accent2 : Theme.surface1
            border.width: kbdFocused ? 2 : 1

            Row {
                anchors.centerIn: parent
                spacing: 10
                Text {
                    text: DockConfig.enabled ? "󰅒" : "󰅓"
                    color: DockConfig.enabled ? Theme.bg : Theme.fg
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 16
                }
                Text {
                    text: DockConfig.enabled ? "Док включён" : "Док выключен"
                    color: DockConfig.enabled ? Theme.bg : Theme.fg
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: DockConfig.setEnabled(!DockConfig.enabled)
            }
        }

        Text {
            text: "Размер иконок"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 12
            font.bold: true
        }

        Row {
            width: parent.width
            spacing: 10

            Repeater {
                model: [28, 36, 44]

                delegate: Rectangle {
                    id: sizeTile
                    required property var modelData
                    required property int index
                    property bool selected: DockConfig.iconSize === sizeTile.modelData
                    property bool kbdFocused: dockPage.cc && dockPage.cc.navZone === "content" && dockPage.cc.currentPage === "dock" && dockPage.cc.contentFocusIndex === 1

                    width: (parent.width - 20) / 3
                    height: 44
                    radius: 10
                    color: sizeTile.selected ? Theme.accent : Theme.surface
                    border.color: sizeTile.kbdFocused ? Theme.accent2 : Theme.surface1
                    border.width: sizeTile.kbdFocused ? 2 : 1

                    Text {
                        anchors.centerIn: parent
                        text: String(sizeTile.modelData) + " px"
                        color: sizeTile.selected ? Theme.bg : Theme.fg
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: DockConfig.setIconSize(sizeTile.modelData)
                    }
                }
            }
        }

        Text {
            text: "Закреплённые приложения"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 12
            font.bold: true
        }

        Column {
            width: parent.width
            spacing: 6

            Repeater {
                model: dockPage.appRows

                delegate: Rectangle {
                    id: appRow
                    required property var modelData
                    required property int index
                    property bool pinned: DockConfig.isPinned(appRow.modelData.id)
                    property bool kbdFocused: dockPage.cc && dockPage.cc.navZone === "content" && dockPage.cc.currentPage === "dock" && dockPage.cc.contentFocusIndex === 2 + appRow.index

                    width: parent.width
                    height: 38
                    radius: 8
                    color: appRow.kbdFocused ? Theme.surface1 : Theme.surface
                    border.color: appRow.pinned ? Theme.accent : Theme.surface1
                    border.width: 1

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: appRow.pinned ? "󰅒" : "󰅓"
                            color: appRow.pinned ? Theme.accent : Theme.fgMuted
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 14
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(appRow.modelData.name || appRow.modelData.id || "")
                            color: Theme.fg
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: DockConfig.togglePin(appRow.modelData.id)
                    }
                }
            }
        }

        Text {
            text: DockConfig.pinnedApps.length === 0
                  ? "Включите док и закрепите хотя бы одно приложение"
                  : "Док скрыт: ни один закреплённый ID не соответствует установленному приложению"
            visible: DockConfig.enabled && DockConfig.resolvedPins.length === 0
            color: Theme.yellow
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 10
            wrapMode: Text.Wrap
        }
    }
}
