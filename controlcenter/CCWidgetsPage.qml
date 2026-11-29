import QtQuick
import QtQuick.Layouts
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

        CCTileGrid {
            id: clockStyleGrid
            property int focusOffset: 0
            width: parent.width
            minTileWidth: 110
            tileHeight: 76
            model: ["digital", "analog"]
            tileDelegate: CCTile {
                required property var modelData
                required property int index
                width: clockStyleGrid.tileWidth
                height: clockStyleGrid.tileHeight
                keyboardFocused: pageWidgets.isFocused(clockStyleGrid, index)
                active: WidgetConfig.clockStyle === modelData
                icon: modelData === "analog" ? "󰥔" : "󰎆"
                text: modelData === "analog" ? "Круглые" : "Обычные"
                onClicked: WidgetConfig.setClockStyle(modelData)
            }
        }

        Text {
            width: parent.width
            text: "Статистика: кольца или живой график за последние 60 секунд."
            color: Theme.fgMuted
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 10
            wrapMode: Text.WordWrap
        }

        CCTileGrid {
            id: statsModeGrid
            property int focusOffset: 2
            width: parent.width
            minTileWidth: 110
            tileHeight: 76
            model: ["rings", "graph"]
            tileDelegate: CCTile {
                required property var modelData
                required property int index
                width: statsModeGrid.tileWidth
                height: statsModeGrid.tileHeight
                keyboardFocused: pageWidgets.isFocused(statsModeGrid, index)
                active: WidgetConfig.statsMode === modelData
                icon: modelData === "graph" ? "󰈚" : "󰍛"
                text: modelData === "graph" ? "График" : "Кольца"
                onClicked: WidgetConfig.setStatsMode(modelData)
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

        CCTileGrid {
            id: clockPosGrid
            property int focusOffset: 4
            width: parent.width
            minTileWidth: 96
            tileHeight: 68
            model: WidgetConfig.positions
            tileDelegate: CCTile {
                required property var modelData
                required property int index
                width: clockPosGrid.tileWidth
                height: clockPosGrid.tileHeight
                keyboardFocused: pageWidgets.isFocused(clockPosGrid, index)
                active: WidgetConfig.clockPosition === modelData
                icon: "󰉢"
                text: modelData
                onClicked: WidgetConfig.setClockPosition(modelData)
            }
        }

        Text {
            text: "Угол статистики"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 13
            font.bold: true
        }

        CCTileGrid {
            id: statsPosGrid
            property int focusOffset: 8
            width: parent.width
            minTileWidth: 96
            tileHeight: 68
            model: WidgetConfig.positions
            tileDelegate: CCTile {
                required property var modelData
                required property int index
                width: statsPosGrid.tileWidth
                height: statsPosGrid.tileHeight
                keyboardFocused: pageWidgets.isFocused(statsPosGrid, index)
                active: WidgetConfig.statsPosition === modelData
                icon: "󰉣"
                text: modelData
                onClicked: WidgetConfig.setStatsPosition(modelData)
            }
        }

        Text {
            text: "Расположение метрик"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 13
            font.bold: true
        }

        CCTileGrid {
            id: orientationGrid
            property int focusOffset: 12
            width: parent.width
            minTileWidth: 110
            tileHeight: 68
            model: WidgetConfig.orientations
            tileDelegate: CCTile {
                required property var modelData
                required property int index
                width: orientationGrid.tileWidth
                height: orientationGrid.tileHeight
                keyboardFocused: pageWidgets.isFocused(orientationGrid, index)
                active: WidgetConfig.statsOrientation === modelData
                icon: "󰡯"
                text: modelData
                onClicked: WidgetConfig.setStatsOrientation(modelData)
            }
        }

        Text {
            text: "Дополнительные метрики"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 13
            font.bold: true
        }

        CCTileGrid {
            id: extraGrid
            property int focusOffset: 14
            width: parent.width
            minTileWidth: 110
            tileHeight: 76
            model: ["network", "temperature"]
            tileDelegate: CCTile {
                required property var modelData
                required property int index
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

        Text {
            text: "Видимость и секунды"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 13
            font.bold: true
        }

        CCTileGrid {
            id: visibilityGrid
            property int focusOffset: 16
            width: parent.width
            minTileWidth: 96
            tileHeight: 76
            model: ["seconds", "clocks", "stats"]
            tileDelegate: CCTile {
                required property var modelData
                required property int index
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
