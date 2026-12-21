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
                            transform: Translate {
                                y: cc.currentPage === "display" ? 0 : 10
                                Behavior on y { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }
                            }
                            Behavior on opacity { NumberAnimation { duration: Theme.motionDuration(cc.currentPage === "display" ? 200 : 120); easing.type: Easing.OutCubic } }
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
                                    color: Theme.chipFill
                                    border.color: Theme.chipFillHover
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
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((20) * FontConfig.scale)}

                                            Column {
                                                width: parent.width - 130
                                                spacing: 2
                                                Text { text: I18n.t("Яркость экрана", "Screen brightness"); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }
                                                Text {
                                                    text: BrightnessService.statusMessage !== "" ? BrightnessService.statusMessage : (BrightnessService.available ? (I18n.t("Устройство: ", "Device: ") + (BrightnessService.device || "backlight")) : (BrightnessService.ready ? I18n.t("Устройство подсветки не найдено", "No backlight found") : I18n.t("Определение устройства...", "Detecting device…")))
                                                    color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); wrapMode: Text.WordWrap; width: parent.width
                                                }
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 70
                                                horizontalAlignment: Text.AlignRight
                                                text: BrightnessService.available ? BrightnessService.percent + "%" : "--"
                                                color: Theme.fg
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((14) * FontConfig.scale)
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
                                                border.color: Theme.chipFillHover

                                                Rectangle {
                                                    width: parent.width * Math.max(0, Math.min(1, BrightnessService.percent / 100))
                                                    height: parent.height
                                                    radius: 4
                                                    color: Theme.yellow
                                                    Behavior on width { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutQuad } }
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
                                                    if (cc.osd) cc.osd.showOsd({ icon: "󰃟", label: I18n.t("Яркость: ", "Brightness: ") + p + "%", value: p })
                                                }
                                                onPressed: (mouse) => updateFromX(mouse.x)
                                                onPositionChanged: (mouse) => { if (pressed) updateFromX(mouse.x) }
                                                onWheel: (wheel) => {
                                                    var step = wheel.angleDelta.y > 0 ? 5 : -5
                                                    var p = Math.max(0, Math.min(100, BrightnessService.percent + step))
                                                    BrightnessService.setPercent(p)
                                                    if (cc.osd) cc.osd.showOsd({ icon: "󰃟", label: I18n.t("Яркость: ", "Brightness: ") + p + "%", value: p })
                                                }
                                            }
                                        }

                                        Item {
                                            width: parent.width
                                            height: stepGrid.implicitHeight

                                            CCTileGrid {
                                                id: stepGrid
                                                anchors.top: parent.top
                                                width: parent.width
                                                minTileWidth: 110
                                                tileHeight: 56
                                                visible: BrightnessService.available
                                                model: [0, 25, 50, 75, 100]
                                                tileDelegate: CCTile {
                                                    required property var modelData
                                                    Layout.preferredWidth: stepGrid.tileWidth
                                                    Layout.preferredHeight: stepGrid.tileHeight
                                                    width: stepGrid.tileWidth
                                                    height: stepGrid.tileHeight
                                                    icon: "󰃟"
                                                    text: modelData + "%"
                                                    active: BrightnessService.percent === modelData
                                                    onClicked: {
                                                        BrightnessService.setPercent(modelData)
                                                        if (cc.osd) cc.osd.showOsd({ icon: "󰃟", label: I18n.t("Яркость: ", "Brightness: ") + modelData + "%", value: modelData })
                                                    }
                                                }
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            visible: !BrightnessService.available
                                            text: BrightnessService.statusMessage !== "" ? BrightnessService.statusMessage : I18n.t("Управление яркостью недоступно: не найдено поддерживаемое устройство подсветки (backlight/brightnessctl/ddcutil).", "No supported brightness device found (backlight/brightnessctl/ddcutil).")
                                            color: Theme.fgMuted
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((11) * FontConfig.scale)
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }
                            }
                        }

