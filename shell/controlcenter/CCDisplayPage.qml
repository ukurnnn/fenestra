pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageDisplay
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageDisplay
        groups: BrightnessService.available ? [stepGrid] : []
    }
                            anchors.fill: parent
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
                                    radius: CCDesign.groupRadius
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
                                                width: Math.max(1, parent.width - (BrightnessService.available ? Math.round(115 * FontConfig.scale) : 50))
                                                spacing: 2
                                                Text { width: parent.width; wrapMode: Text.Wrap; text: I18n.t("Яркость экрана", "Screen brightness"); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }
                                                Text {
                                                    text: BrightnessService.statusMessage !== "" ? BrightnessService.statusMessage : (BrightnessService.available ? (I18n.t("Устройство: ", "Device: ") + (BrightnessService.device || "backlight")) : (BrightnessService.ready ? I18n.t("Устройство подсветки не найдено", "No backlight found") : I18n.t("Определение устройства...", "Detecting device…")))
                                                    color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); wrapMode: Text.WordWrap; width: parent.width
                                                }
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: BrightnessService.available
                                                width: Math.round(70 * FontConfig.scale)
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
                                            height: 32
                                            visible: BrightnessService.available
                                            opacity: BrightnessService.available ? 1 : 0.5

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width
                                                height: Theme.materialActive ? 16 : CCDesign.compact ? 6 : 10
                                                radius: 4
                                                color: Theme.bg
                                                border.color: Theme.chipFillHover

                                                Rectangle {
                                                    width: parent.width * Math.max(0, Math.min(1, BrightnessService.percent / 100))
                                                    height: parent.height
                                                    radius: 4
                                                    color: Theme.yellow
                                                    Behavior on width { enabled: Theme.motionEnabled && !brightnessInput.pressed; NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutQuad } }
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                id: brightnessInput
                                                cursorShape: BrightnessService.available ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                enabled: BrightnessService.available
                                                function updateFromX(x) {
                                                    var p = Math.round(Math.max(0, Math.min(1, x / width)) * 100)
                                                    BrightnessService.setPercent(p)
                                                    if (pageDisplay.cc.osd) pageDisplay.cc.osd.showOsd({ kind: "brightness", icon: "󰃟", label: I18n.t("Яркость: ", "Brightness: ") + p + "%", value: p })
                                                }
                                                onPressed: (mouse) => updateFromX(mouse.x)
                                                onPositionChanged: (mouse) => { if (pressed) updateFromX(mouse.x) }
                                                onWheel: (wheel) => {
                                                    var step = wheel.angleDelta.y > 0 ? 5 : -5
                                                    var p = Math.max(0, Math.min(100, BrightnessService.percent + step))
                                                    BrightnessService.setPercent(p)
                                                    if (pageDisplay.cc.osd) pageDisplay.cc.osd.showOsd({ kind: "brightness", icon: "󰃟", label: I18n.t("Яркость: ", "Brightness: ") + p + "%", value: p })
                                                }
                                            }
                                        }

                                        Item {
                                            width: parent.width
                                            height: visible ? stepGrid.implicitHeight : 0
                                            visible: BrightnessService.available

                                            CCChoiceGrid {
                                                id: stepGrid
                                                anchors.top: parent.top
                                                width: parent.width
                                                minTileWidth: Math.round(58 * FontConfig.scale)
                                                maxTileWidth: Math.round(84 * FontConfig.scale)
                                                maxColumns: 5
                                                tileHeight: Math.max(34, Math.round(32 * FontConfig.scale))
                                                spacing: 6
                                                visible: BrightnessService.available
                                                model: [0, 25, 50, 75, 100]
                                                tileDelegate: CCAction {
                                                    kind: CCAction.Choice
                                                    required property var modelData
                                                    required property int index
                                                    keyboardFocused: pageDisplay.gridNavigation.isFocused(stepGrid, index)
                                                    Layout.preferredWidth: stepGrid.tileWidth
                                                    Layout.preferredHeight: stepGrid.tileHeight
                                                    width: stepGrid.tileWidth
                                                    height: stepGrid.tileHeight
                                                    text: modelData + "%"
                                                    active: BrightnessService.percent === modelData
                                                    onClicked: {
                                                        BrightnessService.setPercent(modelData)
                                                        if (pageDisplay.cc.osd) pageDisplay.cc.osd.showOsd({ kind: "brightness", icon: "󰃟", label: I18n.t("Яркость: ", "Brightness: ") + modelData + "%", value: modelData })
                                                    }
                                                }
                                            }
                                        }


                                    }
                                }
                            }
                        }

