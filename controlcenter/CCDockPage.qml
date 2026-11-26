pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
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

        Item {
            width: parent.width
            readonly property int rows: Math.ceil(sizeRep.count / sizeTiles.cols)
            height: rows * 76 + Math.max(0, rows - 1) * 10
            GridLayout {
                id: sizeTiles
                anchors.top: parent.top
                width: parent.width
                readonly property int minTileW: 96
                readonly property int tileH: 76
                readonly property int gap: 10
                readonly property int cols: Math.max(1, Math.min(sizeRep.count, Math.floor((width + gap) / (minTileW + gap))))
                readonly property real tileW: (width - (cols - 1) * gap) / cols
                columns: cols
                columnSpacing: gap
                rowSpacing: gap

                Repeater {
                    id: sizeRep
                    model: [28, 36, 44]

                    delegate: Rectangle {
                        id: sizeTile
                        required property var modelData
                        required property int index
                        property bool selected: DockConfig.iconSize === sizeTile.modelData
                        property bool kbdFocused: dockPage.cc && dockPage.cc.navZone === "content" && dockPage.cc.currentPage === "dock" && dockPage.cc.contentFocusIndex === 0

                        width: sizeTiles.tileW
                        height: sizeTiles.tileH
                        radius: 14
                        color: (sizeTile.selected || sizeMouse.containsMouse) ? Theme.accent : Theme.surface
                        border.color: sizeTile.kbdFocused ? Theme.accent2 : Theme.surface1
                        border.width: sizeTile.kbdFocused ? 2 : 1
                        Behavior on color { ColorAnimation { duration: 130 } }

                        Column {
                            visible: sizeTiles.tileW < 150
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "󰣆"
                                color: (sizeTile.selected || sizeMouse.containsMouse) ? Theme.bg : Theme.fg
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 22
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 84
                                horizontalAlignment: Text.AlignHCenter
                                text: String(sizeTile.modelData) + " px"
                                color: (sizeTile.selected || sizeMouse.containsMouse) ? Theme.bg : Theme.fg
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }
                        Row {
                            visible: sizeTiles.tileW >= 150
                            anchors.fill: parent
                            anchors.leftMargin: 12; anchors.rightMargin: 12
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 24
                                text: "󰣆"
                                color: (sizeTile.selected || sizeMouse.containsMouse) ? Theme.bg : Theme.fg
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 24
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 32
                                text: String(sizeTile.modelData) + " px"
                                color: (sizeTile.selected || sizeMouse.containsMouse) ? Theme.bg : Theme.fg
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: sizeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: DockConfig.setIconSize(sizeTile.modelData)
                        }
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

                delegate: Item {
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

                    width: appCol.width
                    height: 84

                    Rectangle {
                        width: 112
                        height: 84
                        radius: 14
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: (appRow.pinned || appRow.kbdFocused || appMouse.containsMouse) ? Theme.accent : Theme.surface
                        border.color: appRow.kbdFocused ? Theme.accent2 : Theme.surface1
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 130 } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 4

                            Item {
                                width: 26
                                height: 26
                                anchors.horizontalCenter: parent.horizontalCenter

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
                                    color: (appRow.pinned || appRow.kbdFocused || appMouse.containsMouse) ? Theme.bg : Theme.fg
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 18
                                }
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 96
                                horizontalAlignment: Text.AlignHCenter
                                text: String(appRow.modelData.name || appRow.modelData.id || "")
                                color: (appRow.pinned || appRow.kbdFocused || appMouse.containsMouse) ? Theme.bg : Theme.fg
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: appRow.pinned ? "󰅒" : "󰅓"
                                color: (appRow.pinned || appRow.kbdFocused || appMouse.containsMouse) ? Theme.bg : (appRow.pinned ? Theme.accent : Theme.fgMuted)
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 14
                            }
                        }

                        MouseArea {
                            id: appMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: DockConfig.togglePin(appRow.modelData.id)
                        }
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
