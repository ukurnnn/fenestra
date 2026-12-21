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
    transform: Translate {
        y: cc && cc.currentPage === "widgets" ? 0 : 10
        Behavior on y { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }
    }
    Behavior on opacity { NumberAnimation { duration: Theme.motionDuration(cc && cc.currentPage === "widgets" ? 200 : 120); easing.type: Easing.OutCubic } }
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
        spacing: 12
        bottomPadding: 16

        Text {
            text: I18n.t("Часы на рабочем столе", "Desktop clock")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((14) * FontConfig.scale)
            font.bold: true
        }

        Rectangle {
            width: parent.width
            height: 42
            radius: 12
            color: WidgetConfig.editMode ? Theme.emphasis(true, false, false) : Theme.chipFill
            border.color: WidgetConfig.editMode ? Theme.accent : Theme.chipFillHover
            border.width: 1

            Text {
                anchors.centerIn: parent
                text: WidgetConfig.editMode ? I18n.t("Завершить редактирование", "Finish editing") : I18n.t("Редактировать виджеты", "Edit widgets")
                color: WidgetConfig.editMode ? Theme.accentInk : Theme.fg
                font.family: FontConfig.family
                font.pixelSize: Math.round((11) * FontConfig.scale)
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
            color: Theme.chipFill
            border.color: Theme.chipFillHover
            border.width: 1

            Text {
                anchors.centerIn: parent
                text: I18n.t("Сбросить положение", "Reset position")
                color: Theme.fgMuted
                font.family: FontConfig.family
                font.pixelSize: Math.round((11) * FontConfig.scale)}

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
            color: Theme.chipFill
            border.color: Theme.chipFillHover
            border.width: 1

            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 10

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.t("Размер часов", "Clock size")
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((11) * FontConfig.scale)}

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
            color: Theme.chipFill
            border.color: Theme.chipFillHover
            border.width: 1

            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 10

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.t("Размер статистики", "Statistics size")
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((11) * FontConfig.scale)}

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
                model: ["digital", "analog", "minimal"]
                tileDelegate: CCTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: clockStyleGrid.tileWidth
                    Layout.preferredHeight: clockStyleGrid.tileHeight
                    width: clockStyleGrid.tileWidth
                    height: clockStyleGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(clockStyleGrid, index)
                    active: WidgetConfig.clockStyle === modelData
                    icon: modelData === "analog" ? "󱑂" : (modelData === "minimal" ? "󰦪" : "󰺗")
                    text: modelData === "analog" ? I18n.t("Круглые", "Round") : (modelData === "minimal" ? I18n.t("Минимальные", "Minimal") : I18n.t("Обычные", "Standard"))
                    onClicked: WidgetConfig.setClockStyle(modelData)
                }
            }
        }

        Text {
            text: I18n.t("Статистика", "Statistics")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((14) * FontConfig.scale)
            font.bold: true
        }

        Text {
            width: parent.width
            text: I18n.t("Кольца или живой график за последние 60 секунд.", "Rings or a live graph of the last 60 seconds.")
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)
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
                model: ["rings", "graph", "minimal"]
                tileDelegate: CCTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: statsModeGrid.tileWidth
                    Layout.preferredHeight: statsModeGrid.tileHeight
                    width: statsModeGrid.tileWidth
                    height: statsModeGrid.tileHeight
                    keyboardFocused: pageWidgets.isFocused(statsModeGrid, index)
                    active: WidgetConfig.statsMode === modelData
                    icon: modelData === "graph" ? "󰄪" : (modelData === "minimal" ? "󰦪" : "󰞯")
                    text: modelData === "graph" ? I18n.t("График", "Graph") : (modelData === "minimal" ? I18n.t("Минимальные", "Minimal") : I18n.t("Кольца", "Rings"))
                    onClicked: WidgetConfig.setStatsMode(modelData)
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.chipFill }

        Text {
            text: I18n.t("Угол часов", "Clock corner")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)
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
            text: I18n.t("Своё положение", "Custom position")
            visible: WidgetConfig.clockPosition === "custom"
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)}

        Text {
            text: I18n.t("Угол статистики", "Stats corner")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)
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
            text: I18n.t("Своё положение", "Custom position")
            visible: WidgetConfig.statsPosition === "custom"
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)}

        Text {
            text: I18n.t("Расположение метрик", "Metrics layout")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)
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
                    icon: modelData === "row" ? "󰡎" : "󰡏"
                    text: modelData === "row" ? I18n.t("Строка", "Row") : I18n.t("Колонка", "Column")
                    onClicked: WidgetConfig.setStatsOrientation(modelData)
                }
            }
        }

        Text {
            text: I18n.t("Видимость и секунды", "Visibility and seconds")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)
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
                    icon: modelData === "seconds" ? "󰔛" : (modelData === "clocks" ? "󰥔" : "󰄨")
                    text: modelData === "seconds" ? I18n.t("Секунды", "Seconds") : (modelData === "clocks" ? I18n.t("Часы", "Clock") : I18n.t("Статистика", "Statistics"))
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
