import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import ".."

Flickable {
    id: pageWidgets
    property var cc: null

    anchors.fill: parent
    opacity: cc && cc.currentPage === "widgets" ? 1 : 0
    visible: opacity > 0
    transform: Translate { x: cc && cc.currentPage === "widgets" ? 0 : 12 }
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }
    clip: true
    contentWidth: width
    contentHeight: widgetsCol.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    function isFocused(grid, idx) {
        return cc && cc.navZone === "content" && cc.currentPage === "widgets" && cc.contentFocusIndex === grid.focusOffset + idx
    }

    Column {
        id: widgetsCol
        width: parent.width
        spacing: 14

        Text {
            text: "Часы на рабочем столе"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 14
            font.bold: true
        }

        Rectangle {
            width: parent.width
            height: 42
            radius: 12
            color: WidgetConfig.editMode ? Theme.emphasis(true, false, false) : Theme.surface
            border.color: WidgetConfig.editMode ? Theme.accent : Theme.surface1
            border.width: 1

            Text {
                anchors.centerIn: parent
                text: WidgetConfig.editMode ? "Завершить редактирование" : "Редактировать виджеты"
                color: WidgetConfig.editMode ? Theme.bg : Theme.fg
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
                font.bold: true
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: WidgetConfig.setEditMode(!WidgetConfig.editMode)
            }
        }

        Rectangle {
            width: parent.width
            height: 38
            radius: 12
            color: Theme.surface
            border.color: Theme.surface1
            border.width: 1

            Text {
                anchors.centerIn: parent
                text: "Сбросить положение"
                color: Theme.fgMuted
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: WidgetConfig.resetPositions()
            }
        }

        Rectangle {
            width: parent.width
            height: 42
            radius: 12
            color: Theme.surface
            border.color: Theme.surface1
            border.width: 1

            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 10

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Размер часов"
                    color: Theme.fgMuted
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                }

                Slider {
                    id: clockScaleSlider
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 110
                    height: 24
                    from: 0.7
                    to: 1.8
                    stepSize: 0.05
                    value: WidgetConfig.clockScale
                    onMoved: WidgetConfig.setClockScale(Math.round(value * 100) / 100)

                    background: Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: clockScaleSlider.width
                        height: 6
                        radius: 3
                        color: Theme.bg
                        Rectangle {
                            width: clockScaleSlider.visualPosition * parent.width
                            height: parent.height
                            radius: 3
                            color: Theme.accent
                        }
                    }
                    handle: Rectangle {
                        x: clockScaleSlider.visualPosition * (clockScaleSlider.width - width)
                        y: (clockScaleSlider.height - height) / 2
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

        Rectangle {
            width: parent.width
            height: 42
            radius: 12
            color: Theme.surface
            border.color: Theme.surface1
            border.width: 1

            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 10

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Размер статистики"
                    color: Theme.fgMuted
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                }

                Slider {
                    id: statsScaleSlider
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 140
                    height: 24
                    from: 0.7
                    to: 1.8
                    stepSize: 0.05
                    value: WidgetConfig.statsScale
                    onMoved: WidgetConfig.setStatsScale(Math.round(value * 100) / 100)

                    background: Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: statsScaleSlider.width
                        height: 6
                        radius: 3
                        color: Theme.bg
                        Rectangle {
                            width: statsScaleSlider.visualPosition * parent.width
                            height: parent.height
                            radius: 3
                            color: Theme.accent
                        }
                    }
                    handle: Rectangle {
                        x: statsScaleSlider.visualPosition * (statsScaleSlider.width - width)
                        y: (statsScaleSlider.height - height) / 2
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

        Item {
            width: parent.width
            height: clockStyleGrid.implicitHeight

            CCTileGrid {
                id: clockStyleGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 110
                tileHeight: 76
                model: ["digital", "analog"]
                tileDelegate: CCTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: clockStyleGrid.tileWidth
                    Layout.preferredHeight: clockStyleGrid.tileHeight
                    width: clockStyleGrid.tileWidth
                    height: clockStyleGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(clockStyleGrid, index)
                    active: WidgetConfig.clockStyle === modelData
                    icon: modelData === "analog" ? "󰥔" : "󰎆"
                    text: modelData === "analog" ? "Круглые" : "Обычные"
                    onClicked: WidgetConfig.setClockStyle(modelData)
                }
            }
        }

        Text {
            text: "Статистика"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 14
            font.bold: true
        }

        Text {
            width: parent.width
            text: "кольца или живой график за последние 60 секунд."
            color: Theme.fgMuted
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 10
            wrapMode: Text.WordWrap
        }

        Item {
            width: parent.width
            height: statsModeGrid.implicitHeight

            CCTileGrid {
                id: statsModeGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 110
                tileHeight: 76
                model: ["rings", "graph"]
                tileDelegate: CCTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: statsModeGrid.tileWidth
                    Layout.preferredHeight: statsModeGrid.tileHeight
                    width: statsModeGrid.tileWidth
                    height: statsModeGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(statsModeGrid, index)
                    active: WidgetConfig.statsMode === modelData
                    icon: modelData === "graph" ? "󰈚" : "󰍛"
                    text: modelData === "graph" ? "График" : "Кольца"
                    onClicked: WidgetConfig.setStatsMode(modelData)
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.surface }

        Text {
            text: "Угол часов"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 13
            font.bold: true
        }

        Item {
            width: parent.width
            height: clockPosGrid.implicitHeight

            CCTileGrid {
                id: clockPosGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 96
                tileHeight: 82
                model: WidgetConfig.positions
                tileDelegate: CCCornerTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: clockPosGrid.tileWidth
                    Layout.preferredHeight: clockPosGrid.tileHeight
                    width: clockPosGrid.tileWidth
                    height: clockPosGrid.tileHeight
                    corner: modelData
                    keyboardFocused: pageWidgets.isFocused(clockPosGrid, index)
                    active: WidgetConfig.clockPosition === modelData
                    onClicked: WidgetConfig.setClockPosition(modelData)
                }
            }
        }

        Text {
            width: parent.width
            text: "Своё положение"
            visible: WidgetConfig.clockPosition === "custom"
            color: Theme.fgMuted
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 10
        }

        Text {
            text: "Угол статистики"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 13
            font.bold: true
        }

        Item {
            width: parent.width
            height: statsPosGrid.implicitHeight

            CCTileGrid {
                id: statsPosGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 96
                tileHeight: 82
                model: WidgetConfig.positions
                tileDelegate: CCCornerTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: statsPosGrid.tileWidth
                    Layout.preferredHeight: statsPosGrid.tileHeight
                    width: statsPosGrid.tileWidth
                    height: statsPosGrid.tileHeight
                    corner: modelData
                    keyboardFocused: pageWidgets.isFocused(statsPosGrid, index)
                    active: WidgetConfig.statsPosition === modelData
                    onClicked: WidgetConfig.setStatsPosition(modelData)
                }
            }
        }

        Text {
            width: parent.width
            text: "Своё положение"
            visible: WidgetConfig.statsPosition === "custom"
            color: Theme.fgMuted
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 10
        }

        Text {
            text: "Расположение метрик"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 13
            font.bold: true
        }

        Item {
            width: parent.width
            height: orientationGrid.implicitHeight

            CCTileGrid {
                id: orientationGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 110
                tileHeight: 68
                model: WidgetConfig.orientations
                tileDelegate: CCTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: orientationGrid.tileWidth
                    Layout.preferredHeight: orientationGrid.tileHeight
                    width: orientationGrid.tileWidth
                    height: orientationGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(orientationGrid, index)
                    active: WidgetConfig.statsOrientation === modelData
                    icon: "󰡯"
                    text: modelData
                    onClicked: WidgetConfig.setStatsOrientation(modelData)
                }
            }
        }

        Text {
            text: "Дополнительные метрики"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 13
            font.bold: true
        }

        Item {
            width: parent.width
            height: extraGrid.implicitHeight

            CCTileGrid {
                id: extraGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 110
                tileHeight: 76
                model: ["network", "temperature"]
                tileDelegate: CCTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: extraGrid.tileWidth
                    Layout.preferredHeight: extraGrid.tileHeight
                    width: extraGrid.tileWidth
                    height: extraGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(extraGrid, index)
                    active: modelData === "network" ? WidgetConfig.showNetwork : WidgetConfig.showTemperature
                    icon: modelData === "network" ? "󰖩" : "󰃬"
                    text: modelData === "network" ? "Сеть" : "Температура"
                    subtext: modelData === "network"
                        ? (SystemStats.netRxBps / 1048576).toFixed(1) + " MB/s входящ."
                        : (SystemStats.tempC < 0 ? "нет датчика" : Math.round(SystemStats.tempC) + "°C")
                    onClicked: {
                        if (modelData === "network") WidgetConfig.setShowNetwork(!WidgetConfig.showNetwork)
                        else WidgetConfig.setShowTemperature(!WidgetConfig.showTemperature)
                    }
                }
            }
        }

        Text {
            text: "Видимость и секунды"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 13
            font.bold: true
        }

        Item {
            width: parent.width
            height: visibilityGrid.implicitHeight

            CCTileGrid {
                id: visibilityGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: 96
                tileHeight: 76
                model: ["seconds", "clocks", "stats"]
                tileDelegate: CCTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: visibilityGrid.tileWidth
                    Layout.preferredHeight: visibilityGrid.tileHeight
                    width: visibilityGrid.tileWidth
                    height: visibilityGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(visibilityGrid, index)
                    active: modelData === "seconds" ? WidgetConfig.clockShowSeconds
                          : modelData === "clocks" ? WidgetConfig.clocksEnabled
                          : WidgetConfig.statsEnabled
                    icon: modelData === "seconds" ? "󰥔" : (modelData === "clocks" ? "󰎆" : "󰍛")
                    text: modelData === "seconds" ? "Секунды" : (modelData === "clocks" ? "Часы" : "Статистика")
                    onClicked: {
                        if (modelData === "seconds") WidgetConfig.setClockShowSeconds(!WidgetConfig.clockShowSeconds)
                        else if (modelData === "clocks") WidgetConfig.setClocksEnabled(!WidgetConfig.clocksEnabled)
                        else WidgetConfig.setStatsEnabled(!WidgetConfig.statsEnabled)
                    }
                }
            }
        }
    }
}
