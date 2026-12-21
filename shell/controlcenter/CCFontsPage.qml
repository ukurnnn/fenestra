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
        Behavior on y { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }
    }
    Behavior on opacity { NumberAnimation { duration: Theme.motionDuration(cc.currentPage === "fonts" ? 200 : 120); easing.type: Easing.OutCubic } }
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
            text: I18n.t("Шрифт интерфейса", "Interface font")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((14) * FontConfig.scale)
            font.bold: true
        }

        // Живой предпросмотр выбранного шрифта.
        Rectangle {
            width: parent.width
            radius: 12
            color: Theme.glassEnabled ? Theme.chipFill : Theme.bg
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
                        font.pixelSize: Math.round((20) * FontConfig.scale)}
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.t("Aa Бб Вв 0123 — 50%", "Aa Bb Cc 0123 — 50%")
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((22) * FontConfig.scale)
                        font.bold: true
                    }
                }

                Text {
                    width: parent.width
                    text: I18n.t("Съешь ещё этих мягких французских булок, да выпей чаю.", "The quick brown fox jumps over the lazy dog.")
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((12) * FontConfig.scale)
                    wrapMode: Text.WordWrap
                }

                Text {
                    width: parent.width
                    text: I18n.t("Иконки: 󰕾 󰖩 󰍛 󰐥 󰅒 󰏘 󰥔 󰝰", "Icons: 󰕾 󰖩 󰍛 󰐥 󰅒 󰏘 󰥔 󰝰")
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((14) * FontConfig.scale)}

                Text {
                    width: parent.width
                    color: Theme.accent
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((10) * FontConfig.scale)
                    text: {
                        var m = FontConfig.metaFor(FontConfig.family)
                        return I18n.t("Активно: ", "Active: ") + (m ? m.label : FontConfig.family)
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.chipFill }

        Text {
            text: I18n.t("Доступные шрифты", "Available fonts")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((14) * FontConfig.scale)
            font.bold: true
        }

        Text {
            width: parent.width
            text: I18n.t("Все варианты — Nerd Font с иконками, поэтому глифы интерфейса остаются на месте. Изменение применяется сразу ко всему интерфейсу.", "All options include Nerd Font icons. Changes apply immediately throughout the shell.")
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)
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
                    readonly property bool onAccent: active || kbdFocused || (hovered && !Theme.materialActive)
                    color: (active || kbdFocused || hovered) ? Theme.emphasis(active, kbdFocused, hovered) : Theme.chipFill
                    border.color: kbdFocused ? Theme.accent2 : (active ? Theme.accent : Theme.chipFillHover)
                    border.width: kbdFocused ? 2 : 1
                    Behavior on color { ColorAnimation { duration: Theme.motionDuration(140) } }

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 16
                        spacing: 3

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Aa 0123 󰕾"
                            color: fontTile.onAccent ? Theme.accentInk : Theme.fg
                            font.family: fontTile.modelData.family
                            font.pixelSize: Math.round((22) * FontConfig.scale)}

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: fontTile.modelData.label
                            color: fontTile.onAccent ? Theme.accentInk : Theme.fg
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((11) * FontConfig.scale)
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: fontTile.modelData.note
                            color: fontTile.onAccent ? Theme.accentInk : Theme.fgMuted
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((9) * FontConfig.scale)
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 6
                        anchors.rightMargin: 8
                        text: fontTile.active ? "󰄬" : ""
                        color: fontTile.onAccent ? Theme.accentInk : Theme.accent
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((13) * FontConfig.scale)}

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

        Rectangle { width: parent.width; height: 1; color: Theme.chipFill }

        Row {
            width: parent.width
            spacing: 8
            Text {
                text: I18n.t("Размер шрифта", "Font size")
                color: Theme.fg
                font.family: FontConfig.family
                font.pixelSize: Math.round((14) * FontConfig.scale)
                font.bold: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round(FontConfig.scale * 100) + "%"
                color: Theme.accent
                font.family: FontConfig.family
                font.pixelSize: Math.round((12) * FontConfig.scale)
                font.bold: true
            }
        }

        Item {
            width: parent.width
            height: sizeGrid.implicitHeight

            CCTileGrid {
                id: sizeGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 84
                tileHeight: 44
                model: FontConfig.scalePresets
                tileDelegate: Rectangle {
                    id: sizeTile
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: sizeGrid.tileWidth
                    Layout.preferredHeight: sizeGrid.tileHeight
                    width: sizeGrid.tileWidth
                    height: sizeGrid.tileHeight
                    radius: 12
                    property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "fonts" && cc.contentFocusIndex === FontConfig.availableFonts.length + index
                    readonly property bool hovered: szMouse.containsMouse
                    property bool active: Math.abs(FontConfig.scale - modelData) < 0.001
                    readonly property bool onAccent: active || kbdFocused || (hovered && !Theme.materialActive)
                    color: (active || kbdFocused || hovered) ? Theme.emphasis(active, kbdFocused, hovered) : Theme.chipFill
                    border.color: kbdFocused ? Theme.accent2 : (active ? Theme.accent : Theme.chipFillHover)
                    border.width: kbdFocused ? 2 : 1
                    Behavior on color { ColorAnimation { duration: Theme.motionDuration(140) } }

                    Text {
                        anchors.centerIn: parent
                        text: Math.round(sizeTile.modelData * 100) + "%"
                        color: sizeTile.onAccent ? Theme.accentInk : Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((12) * FontConfig.scale)
                        font.bold: true
                    }

                    MouseArea {
                        id: szMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: FontConfig.setScale(sizeTile.modelData)
                    }
                }
            }
        }

        // Тонкая подстройка масштаба — свой ползунок в стиле темы.
        Item {
            id: sizeSlider
            width: parent.width
            height: 30
            readonly property real frac: (FontConfig.scale - FontConfig.minScale)
                / (FontConfig.maxScale - FontConfig.minScale)

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 6
                radius: 3
                color: Theme.chipFillHover

                Rectangle {
                    width: parent.width * sizeSlider.frac
                    height: parent.height
                    radius: parent.radius
                    color: Theme.accent
                }
            }

            Rectangle {
                width: 18; height: 18; radius: 9
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(sizeSlider.width - width,
                    sizeSlider.frac * sizeSlider.width - width / 2))
                color: Theme.fg
                border.color: Theme.accent
                border.width: 2
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                function applyFrom(x) {
                    var f = Math.max(0, Math.min(1, x / sizeSlider.width))
                    FontConfig.setScale(FontConfig.minScale + f * (FontConfig.maxScale - FontConfig.minScale))
                }
                onPressed: (mouse) => applyFrom(mouse.x)
                onPositionChanged: (mouse) => { if (pressed) applyFrom(mouse.x) }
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
                    keyboardFocused: cc.navZone === "content" && cc.currentPage === "fonts" && cc.contentFocusIndex === FontConfig.availableFonts.length + FontConfig.scalePresets.length
                    active: FontConfig.family === FontConfig.defaultFamily
                    icon: "󰑓"
                    text: I18n.t("Сбросить шрифт", "Reset font")
                    subtext: I18n.t("вернуть JetBrains Mono", "restore JetBrains Mono")
                    onClicked: FontConfig.reset()
                }
            }
        }
    }
}
