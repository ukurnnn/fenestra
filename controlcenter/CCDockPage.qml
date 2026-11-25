pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Widgets
import ".."

Flickable {
    id: dockPage
    property var cc: null
    readonly property var appRows: DockConfig.availableApps || []

    function ensureFocusVisible() {
        if (!dockPage.cc || dockPage.cc.currentPage !== "dock" || dockPage.cc.navZone !== "content") return
        var item = appCol.children[dockPage.cc.contentFocusIndex - 1]
        if (!item) return
        var top = dockPage.contentItem.mapFromItem(item, 0, 0).y
        var bottom = top + item.height
        if (top < dockPage.contentY + 4) dockPage.contentY = Math.max(0, top - 4)
        else if (bottom > dockPage.contentY + dockPage.height - 4)
            dockPage.contentY = bottom - dockPage.height + 4
    }

    Connections {
        target: dockPage.cc
        function onContentFocusIndexChanged() { dockPage.ensureFocusVisible() }
        function onNavZoneChanged() { dockPage.ensureFocusVisible() }
        function onCurrentPageChanged() { dockPage.ensureFocusVisible() }
    }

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
                    property bool kbdFocused: dockPage.cc && dockPage.cc.navZone === "content" && dockPage.cc.currentPage === "dock" && dockPage.cc.contentFocusIndex === 0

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
            id: appCol
            width: parent.width
            spacing: 6

            Repeater {
                model: dockPage.appRows

                delegate: Rectangle {
                    id: appRow
                    required property var modelData
                    required property int index
                    property bool pinned: DockConfig.isPinned(appRow.modelData.id)
                    property bool kbdFocused: dockPage.cc && dockPage.cc.navZone === "content" && dockPage.cc.currentPage === "dock" && dockPage.cc.contentFocusIndex === 1 + appRow.index
                    property string iconName: String(appRow.modelData.icon || "")
                    property string iconSource: {
                        if (iconName === "") return ""
                        if (iconName.indexOf("/") !== -1 || iconName.indexOf("file://") === 0)
                            return iconName.indexOf("file://") === 0 ? iconName : ("file://" + iconName)
                        return Quickshell.iconPath(iconName, "application-x-executable")
                    }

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

                        Item {
                            width: 24
                            height: 24
                            anchors.verticalCenter: parent.verticalCenter

                            IconImage {
                                id: appIcon
                                anchors.fill: parent
                                source: appRow.iconSource
                                visible: appRow.iconSource !== "" && status !== Image.Error
                                asynchronous: true
                                mipmap: true
                                smooth: true
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: appRow.iconSource === "" || appIcon.status === Image.Error
                                text: "󰣆"
                                color: Theme.fg
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 14
                            }
                        }

                        Text {
                            width: parent.width - 58
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(appRow.modelData.name || appRow.modelData.id || "")
                            color: Theme.fg
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }

                        Text {
                            width: 18
                            anchors.verticalCenter: parent.verticalCenter
                            text: appRow.pinned ? "󰅒" : "󰅓"
                            color: appRow.pinned ? Theme.accent : Theme.fgMuted
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 14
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
                  ? "Закрепите хотя бы одно приложение"
                  : "Док скрыт: ни один закреплённый ID не соответствует видимому установленному приложению"
            visible: DockConfig.resolvedPins.length === 0
            color: Theme.yellow
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 10
            wrapMode: Text.Wrap
        }
    }
}
