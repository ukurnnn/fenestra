import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageFonts
    property var cc: null
    anchors.fill: parent
    opacity: cc.currentPage === "fonts" ? 1 : 0
    visible: opacity > 0
    transform: Translate {
        y: cc.currentPage === "fonts" ? 0 : 10
        Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }
    Behavior on opacity { NumberAnimation { duration: cc.currentPage === "fonts" ? 200 : 120; easing.type: Easing.OutCubic } }
    clip: true
    contentWidth: width
    contentHeight: fontsCol.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: fontsCol
        width: parent.width
        spacing: 12
        bottomPadding: 16

        Text {
            text: "Шрифт интерфейса"
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: 14
            font.bold: true
        }

        // Живой предпросмотр выбранного шрифта.
        Rectangle {
            width: parent.width
            radius: 12
            color: Theme.glassEnabled && !Theme.obsidianActive ? Theme.chipFill : Theme.bg
            border.color: Theme.chipFillHover
            border.width: 1
            implicitHeight: previewCol.implicitHeight + 20

            Column {
                id: previewCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 12
                spacing: 6

                Row {
                    width: parent.width
                    spacing: 10
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰛖"
                        color: Theme.accent
                        font.family: FontConfig.family
                        font.pixelSize: 20
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Aa Бб Вв 0123 — 50%"
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: 22
                        font.bold: true
                    }
                }

                Text {
                    width: parent.width
                    text: "Съешь ещё этих мягких французских булок, да выпей чаю."
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }

                Text {
                    width: parent.width
                    text: "Иконки: 󰕾 󰖩 󰍛 󰐥 󰅒 󰏘 󰥔 󰝰"
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: 14
                }

                Text {
                    width: parent.width
                    color: Theme.accent
                    font.family: FontConfig.family
                    font.pixelSize: 10
                    text: {
                        var m = FontConfig.metaFor(FontConfig.family)
                        return "Активно: " + (m ? m.label : FontConfig.family)
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.chipFill }

        Text {
            text: "Доступные шрифты"
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: 14
            font.bold: true
        }

        Text {
            width: parent.width
            text: "Все варианты — Nerd Font с иконками, поэтому глифы интерфейса остаются на месте. Изменение применяется сразу ко всему интерфейсу."
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: 10
            wrapMode: Text.WordWrap
        }

        Item {
            width: parent.width
            height: fontGrid.implicitHeight

            CCTileGrid {
                id: fontGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 150
                tileHeight: 96
                model: FontConfig.availableFonts
                tileDelegate: Rectangle {
                    id: fontTile
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: fontGrid.tileWidth
                    Layout.preferredHeight: fontGrid.tileHeight
                    width: fontGrid.tileWidth
                    height: fontGrid.tileHeight
                    radius: 14
                    property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "fonts" && cc.contentFocusIndex === index
                    readonly property bool hovered: fontMouse.containsMouse
                    property bool active: FontConfig.family === modelData.family
                    readonly property bool onAccent: active || kbdFocused || (hovered && !Theme.obsidianActive)
                    color: (active || kbdFocused || hovered) ? Theme.emphasis(active, kbdFocused, hovered) : Theme.chipFill
                    border.color: kbdFocused ? Theme.accent2 : (active ? Theme.accent : Theme.chipFillHover)
                    border.width: kbdFocused ? 2 : 1
                    Behavior on color { ColorAnimation { duration: 140 } }

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 16
                        spacing: 3

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Aa 0123 󰕾"
                            color: fontTile.onAccent ? Theme.onAccent : Theme.fg
                            font.family: fontTile.modelData.family
                            font.pixelSize: 22
                        }

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: fontTile.modelData.label
                            color: fontTile.onAccent ? Theme.onAccent : Theme.fg
                            font.family: FontConfig.family
                            font.pixelSize: 11
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: fontTile.modelData.note
                            color: fontTile.onAccent ? Theme.onAccent : Theme.fgMuted
                            font.family: FontConfig.family
                            font.pixelSize: 9
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 6
                        anchors.rightMargin: 8
                        text: fontTile.active ? "󰄬" : ""
                        color: fontTile.onAccent ? Theme.onAccent : Theme.accent
                        font.family: FontConfig.family
                        font.pixelSize: 13
                    }

                    MouseArea {
                        id: fontMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: FontConfig.setFamily(fontTile.modelData.family)
                    }
                }
            }
        }

        Item {
            width: parent.width
            height: resetGrid.implicitHeight

            CCTileGrid {
                id: resetGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 150
                tileHeight: 60
                maxColumns: 3
                model: ["reset"]
                tileDelegate: CCTile {
                    required property var modelData
                    Layout.preferredWidth: resetGrid.tileWidth
                    Layout.preferredHeight: resetGrid.tileHeight
                    width: resetGrid.tileWidth
                    height: resetGrid.tileHeight
                    keyboardFocused: cc.navZone === "content" && cc.currentPage === "fonts" && cc.contentFocusIndex === FontConfig.availableFonts.length
                    active: FontConfig.family === FontConfig.defaultFamily
                    icon: "󰑓"
                    text: "Сбросить шрифт"
                    subtext: "вернуть JetBrains Mono"
                    onClicked: FontConfig.reset()
                }
            }
        }
    }
}
