pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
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

        Rectangle {
            width: parent.width
            height: 52
            radius: 14
            color: Theme.surface
            border.color: dockPage.cc && dockPage.cc.navZone === "content" && dockPage.cc.currentPage === "dock" && dockPage.cc.contentFocusIndex === 0 ? Theme.accent2 : Theme.surface1
            border.width: 1

            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 10

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: DockConfig.iconSize + " px"
                    color: Theme.fgMuted
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                }

                Slider {
                    id: sizeSlider
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 70
                    from: 24
                    to: 56
                    stepSize: 2
                    value: DockConfig.iconSize
                    onMoved: DockConfig.setIconSize(Math.round(value))

                    background: Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: sizeSlider.width
                        height: 6
                        radius: 3
                        color: Theme.bg
                        Rectangle {
                            width: sizeSlider.visualPosition * parent.width
                            height: parent.height
                            radius: 3
                            color: Theme.accent
                        }
                    }
                    handle: Rectangle {
                        x: sizeSlider.visualPosition * (sizeSlider.width - width)
                        y: (sizeSlider.height - height) / 2
                        width: 14
                        height: 14
                        radius: 7
                        color: Theme.accent2
                        border.color: Theme.bg
                        border.width: 1
                    }
                }
            }
        }

        Text {
            text: "Положение"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 12
            font.bold: true
        }

        Item {
            width: parent.width
            readonly property int rows: Math.ceil(posRep.count / posTiles.cols)
            height: rows * 68 + Math.max(0, rows - 1) * 10
            GridLayout {
                id: posTiles
                anchors.top: parent.top
                width: parent.width
                readonly property int tileW: 96
                readonly property int tileH: 68
                readonly property int gap: 10
                readonly property int cols: Math.max(1, Math.min(posRep.count, Math.floor((width + gap) / (tileW + gap))))
                columns: cols
                columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                rowSpacing: gap

                Repeater {
                    id: posRep
                    model: [
                        { id: "bottom", label: "Внизу", icon: "󰅁" },
                        { id: "left", label: "Слева", icon: "󰅂" },
                        { id: "right", label: "Справа", icon: "󰅃" },
                        { id: "top", label: "Сверху", icon: "󰅀" }
                    ]

                    delegate: Rectangle {
                        id: posTile
                        required property var modelData
                        required property int index
                        property bool selected: DockConfig.position === posTile.modelData.id

                        width: posTiles.tileW
                        height: posTiles.tileH
                        radius: 14
                        color: (posTile.selected || posMouse.containsMouse) ? Theme.accent : Theme.surface
                        border.color: Theme.surface1
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 130 } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: posTile.modelData.icon
                                color: (posTile.selected || posMouse.containsMouse) ? Theme.bg : Theme.fg
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 18
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: posTile.modelData.label
                                color: (posTile.selected || posMouse.containsMouse) ? Theme.bg : Theme.fgMuted
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                            }
                        }

                        MouseArea {
                            id: posMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: DockConfig.setPosition(posTile.modelData.id)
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
