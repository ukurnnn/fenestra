import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageDisplay
    property var cc: null
                            anchors.fill: parent
                            opacity: cc.currentPage === "display" ? 1 : 0
                            visible: opacity > 0
                            transform: Translate { x: cc.currentPage === "display" ? 0 : 12 }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }
                            clip: true
                            contentWidth: width
                            contentHeight: displayCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: displayCol
                                width: parent.width
                                spacing: 12

                                Rectangle {
                                    width: parent.width
                                    radius: 14
                                    color: Theme.surface
                                    border.color: Theme.surface1
                                    border.width: 1
                                    implicitHeight: brightPageCol.implicitHeight + 24

                                    Column {
                                        id: brightPageCol
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 12

                                        Row {
                                            width: parent.width
                                            spacing: 10

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: BrightnessService.percent >= 67 ? "󰃠" : (BrightnessService.percent >= 34 ? "󰃟" : "󰃞")
                                                color: BrightnessService.available ? Theme.yellow : Theme.fgMuted
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 20
                                            }

                                            Column {
                                                width: parent.width - 130
                                                spacing: 2
                                                Text { text: "Яркость экрана"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; font.bold: true }
                                                Text {
                                                    text: BrightnessService.statusMessage !== "" ? BrightnessService.statusMessage : (BrightnessService.available ? ("Устройство: " + (BrightnessService.device || "backlight")) : (BrightnessService.ready ? "Устройство подсветки не найдено" : "Определение устройства..."))
                                                    color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; wrapMode: Text.WordWrap; width: parent.width
                                                }
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 70
                                                horizontalAlignment: Text.AlignRight
                                                text: BrightnessService.available ? BrightnessService.percent + "%" : "--"
                                                color: Theme.fg
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 14
                                                font.bold: true
                                            }
                                        }

                                        Item {
                                            width: parent.width
                                            height: 22
                                            visible: BrightnessService.available
                                            opacity: BrightnessService.available ? 1 : 0.5

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width
                                                height: 8
                                                radius: 4
                                                color: Theme.bg
                                                border.color: Theme.surface1

                                                Rectangle {
                                                    width: parent.width * Math.max(0, Math.min(1, BrightnessService.percent / 100))
                                                    height: parent.height
                                                    radius: 4
                                                    color: Theme.yellow
                                                    Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                anchors.margins: -4
                                                cursorShape: BrightnessService.available ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                enabled: BrightnessService.available
                                                function updateFromX(x) {
                                                    var p = Math.round(Math.max(0, Math.min(1, x / width)) * 100)
                                                    BrightnessService.setPercent(p)
                                                    if (cc.osd) cc.osd.showOsd({ icon: "󰃟", label: "Яркость: " + p + "%", value: p })
                                                }
                                                onPressed: (mouse) => updateFromX(mouse.x)
                                                onPositionChanged: (mouse) => { if (pressed) updateFromX(mouse.x) }
                                                onWheel: (wheel) => {
                                                    var step = wheel.angleDelta.y > 0 ? 5 : -5
                                                    var p = Math.max(0, Math.min(100, BrightnessService.percent + step))
                                                    BrightnessService.setPercent(p)
                                                    if (cc.osd) cc.osd.showOsd({ icon: "󰃟", label: "Яркость: " + p + "%", value: p })
                                                }
                                            }
                                        }

                                        Item {
                                            width: parent.width
                                            readonly property int rows: Math.ceil(stepRep.count / stepTiles.cols)
                                            height: rows * 56 + Math.max(0, rows - 1) * 10
                                            GridLayout {
                                                id: stepTiles
                                                anchors.top: parent.top
                                                width: parent.width
                                                readonly property int minTileW: 52
                                                readonly property int tileH: 56
                                                readonly property int gap: 10
                                                readonly property int cols: Math.max(1, Math.min(stepRep.count, Math.floor((width + gap) / (minTileW + gap))))
                                                readonly property real tileW: (width - (cols - 1) * gap) / cols
                                                columns: cols
                                                columnSpacing: gap
                                                rowSpacing: gap
                                                visible: BrightnessService.available

                                                Repeater {
                                                    id: stepRep
                                                    model: [0, 25, 50, 75, 100]
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        width: stepTiles.tileW
                                                        height: stepTiles.tileH
                                                        radius: 14
                                                        color: (stepMouse.containsMouse || BrightnessService.percent === modelData) ? Theme.accent : Theme.surface1
                                                        border.color: BrightnessService.percent === modelData ? Theme.accent : Theme.surface1
                                                        border.width: 1
                                                        Behavior on color { ColorAnimation { duration: 120 } }

                                                        Column {
                                                            visible: stepTiles.tileW < 150
                                                            anchors.centerIn: parent
                                                            spacing: 4
                                                            Text {
                                                                anchors.horizontalCenter: parent.horizontalCenter
                                                                text: "󰃟"
                                                                color: (stepMouse.containsMouse || BrightnessService.percent === modelData) ? Theme.bg : Theme.fg
                                                                font.family: "JetBrainsMono Nerd Font"
                                                                font.pixelSize: 18
                                                            }
                                                            Text {
                                                                anchors.horizontalCenter: parent.horizontalCenter
                                                                text: modelData + "%"
                                                                color: (stepMouse.containsMouse || BrightnessService.percent === modelData) ? Theme.bg : Theme.fg
                                                                font.family: "JetBrainsMono Nerd Font"
                                                                font.pixelSize: 10
                                                                elide: Text.ElideRight
                                                            }
                                                        }
                                                        Row {
                                                            visible: stepTiles.tileW >= 150
                                                            anchors.fill: parent
                                                            anchors.leftMargin: 12; anchors.rightMargin: 12
                                                            spacing: 8
                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                width: 22
                                                                text: "󰃟"
                                                                color: (stepMouse.containsMouse || BrightnessService.percent === modelData) ? Theme.bg : Theme.fg
                                                                font.family: "JetBrainsMono Nerd Font"
                                                                font.pixelSize: 22
                                                            }
                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                width: parent.width - 30
                                                                text: modelData + "%"
                                                                color: (stepMouse.containsMouse || BrightnessService.percent === modelData) ? Theme.bg : Theme.fg
                                                                font.family: "JetBrainsMono Nerd Font"
                                                                font.pixelSize: 12
                                                                elide: Text.ElideRight
                                                            }
                                                        }
                                                        MouseArea {
                                                            id: stepMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                BrightnessService.setPercent(modelData)
                                                                if (cc.osd) cc.osd.showOsd({ icon: "󰃟", label: "Яркость: " + modelData + "%", value: modelData })
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            visible: !BrightnessService.available
                                            text: BrightnessService.statusMessage !== "" ? BrightnessService.statusMessage : "Управление яркостью недоступно: не найдено поддерживаемое устройство подсветки (backlight/brightnessctl/ddcutil)."
                                            color: Theme.fgMuted
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 11
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }
                            }
                        }

