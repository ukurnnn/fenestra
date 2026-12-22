pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageBar
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageBar
        groups: [styleGrid, positionGrid, workspaceGrid, outputChooser.targets, outputChooser.options, actionsGrid]
    }
                            anchors.fill: parent
                            clip: true
                            contentWidth: width
                            contentHeight: barCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: barCol
                                width: parent.width
                                spacing: 12
                                bottomPadding: 16

                                Text {
                                    text: I18n.t("Стиль бара", "Bar style")
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((14) * FontConfig.scale)
                                    font.bold: true
                                }

                                Item {
                                    width: parent.width
                                    height: styleGrid.implicitHeight

                                    CCTileGrid {
                                        id: styleGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: 112
                                        tileHeight: 84
                                        model: [
                                            { id: "islands", icon: "󰕰", label: I18n.t("Островки", "Islands"), note: I18n.t("По секциям", "Sections") },
                                            { id: "dynamic", icon: "󰝰", label: "Dynamic Island", note: I18n.t("Центр, растёт в обе стороны", "Expands from center") },
                                            { id: "monolithic", icon: "󰘔", label: I18n.t("Монолитный", "Unified"), note: I18n.t("Плавающий", "Floating") },
                                            { id: "full", icon: "󰍹", label: I18n.t("На всю ширину", "Full width"), note: I18n.t("От края до края", "Edge to edge") }
                                        ]
                                        tileDelegate: CCTile {
                                            required property var modelData
                                            required property int index
                                            Layout.preferredWidth: styleGrid.tileWidth
                                            Layout.preferredHeight: styleGrid.tileHeight
                                            width: styleGrid.tileWidth
                                            height: styleGrid.tileHeight
                                            keyboardFocused: pageBar.cc.navZone === "content" && pageBar.cc.currentPage === "bar" && pageBar.cc.contentFocusIndex === index
                                            active: BarConfig.style === modelData.id
                                            icon: modelData.icon
                                            text: modelData.label
                                            subtext: modelData.note || ""
                                            onClicked: BarConfig.setStyle(modelData.id)
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: I18n.t("Текущий режим: ", "Current mode: ") + (BarConfig.style === "full" ? I18n.t("монолитный на всю ширину (от края до края)", "full width (edge to edge)") : (BarConfig.style === "monolithic" ? I18n.t("монолитный (плавающий)", "unified (floating)") : (BarConfig.style === "dynamic" ? I18n.t("Dynamic Island (по центру, растёт в обе стороны)", "Dynamic Island (expands from center)") : I18n.t("островки", "islands"))))
                                    color: Theme.fgMuted
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((11) * FontConfig.scale)}

                                Text {
                                    text: I18n.t("Сторона бара", "Bar edge")
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round(14 * FontConfig.scale)
                                    font.bold: true
                                }

                                CCTileGrid {
                                    id: positionGrid
                                    width: parent.width
                                    minTileWidth: 105
                                    maxColumns: 4
                                    tileHeight: Math.round(58 * FontConfig.scale)
                                    model: BarConfig.positions
                                    tileDelegate: CCTile {
                                        id: edgeTile
                                        required property var modelData
                                        required property int index
                                        width: positionGrid.tileWidth
                                        height: positionGrid.tileHeight
                                        Layout.preferredWidth: width
                                        Layout.preferredHeight: height
                                        iconDelegate: CCScreenEdgeIcon {
                                            edge: edgeTile.modelData.id
                                            ink: edgeTile.ink
                                            sizeScale: FontConfig.scale
                                        }
                                        text: modelData.label
                                        active: BarConfig.effectivePosition === modelData.id
                                        keyboardFocused: pageBar.gridNavigation.isFocused(positionGrid, index)
                                        onClicked: BarConfig.setPosition(modelData.id)
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: Theme.chipFill }

                                Text {
                                    text: I18n.t("Индикаторы рабочих столов", "Workspace indicators")
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round(14 * FontConfig.scale)
                                    font.bold: true
                                }

                                CCTileGrid {
                                    id: workspaceGrid
                                    width: parent.width
                                    minTileWidth: Math.round(112 * FontConfig.scale)
                                    maxColumns: 3
                                    tileHeight: Math.round(66 * FontConfig.scale)
                                    model: BarConfig.workspaceStyles
                                    tileDelegate: CCTile {
                                        id: workspaceTile
                                        required property var modelData
                                        required property int index
                                        Layout.preferredWidth: workspaceGrid.tileWidth
                                        Layout.preferredHeight: workspaceGrid.tileHeight
                                        width: workspaceGrid.tileWidth
                                        height: workspaceGrid.tileHeight
                                        iconDelegate: WorkspaceStyleSample { variant: workspaceTile.modelData.id }
                                        text: modelData.label
                                        active: BarConfig.workspaceStyle === modelData.id
                                        keyboardFocused: pageBar.gridNavigation.isFocused(workspaceGrid, index)
                                        onClicked: BarConfig.setWorkspaceStyle(modelData.id)
                                    }
                                }

                                CCOutputChooser {
                                    id: outputChooser
                                    width: parent.width
                                    config: BarConfig
                                    navigation: pageBar.gridNavigation
                                }

                                Text {
                                    text: I18n.t("Модули бара", "Bar modules")
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((14) * FontConfig.scale)
                                    font.bold: true
                                }

                                Text {
                                    width: parent.width
                                    text: I18n.t("Меняйте секцию, порядок и видимость — изменения применяются сразу.", "Arrange the module groups, order and visibility. Changes take effect immediately.")
                                    color: Theme.fgMuted
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((10) * FontConfig.scale)
                                    wrapMode: Text.WordWrap
                                }

                                Rectangle {
                                    width: parent.width
                                    radius: 12
                                    color: Theme.glassEnabled ? Theme.chipFill : Theme.bg
                                    border.color: Theme.chipFillHover
                                    implicitHeight: barPreviewHint.implicitHeight + 16

                                    Text {
                                        id: barPreviewHint
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        horizontalAlignment: Text.AlignHCenter
                                        text: BarConfig.sectionLabel("left") + "      ·      " + BarConfig.sectionLabel("center") + "      ·      " + BarConfig.sectionLabel("right")
                                        color: Theme.fgMuted
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round((11) * FontConfig.scale)
                                        elide: Text.ElideRight
                                    }
                                }

                                Row {
                                    id: modulesBoard
                                    width: parent.width
                                    spacing: 12

                                    Repeater {
                                        model: [
                                            { id: "left", title: BarConfig.sectionLabel("left"), icon: "󰉢" },
                                            { id: "center", title: I18n.t("Центр", "Center"), icon: "󰘞" },
                                            { id: "right", title: BarConfig.sectionLabel("right"), icon: "󰉣" }
                                        ]

                                        delegate: Rectangle {
                                            id: sectionCard
                                            required property var modelData
                                            property string sectionId: modelData.id
                                            width: (modulesBoard.width - 24) / 3
                                            radius: 12
                                            color: Theme.chipFill
                                            border.color: Theme.chipFillHover
                                            border.width: 1
                                            implicitHeight: secInner.implicitHeight + 16

                                            Column {
                                                id: secInner
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.top: parent.top
                                                anchors.margins: 8
                                                spacing: 8

                                                Rectangle {
                                                    width: parent.width
                                                    height: 30
                                                    radius: 8
                                                    color: Theme.chipFillHover

                                                    Row {
                                                        anchors.centerIn: parent
                                                        spacing: 6
                                                        Text { text: sectionCard.modelData.icon; color: Theme.accent; font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale)}
                                                        Text { text: sectionCard.modelData.title; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale); font.bold: true }
                                                    }
                                                }

                                                Repeater {
                                                    model: {
                                                        var _o = BarConfig.moduleOrder
                                                        var _h = BarConfig.hiddenModules
                                                        return ((BarConfig.moduleOrder && BarConfig.moduleOrder[sectionCard.sectionId]) ? BarConfig.moduleOrder[sectionCard.sectionId] : []).slice()
                                                    }

                                                    delegate: Rectangle {
                                                        id: moduleCard
                                                        required property var modelData
                                                        required property int index
                                                        property string moduleId: modelData
                                                        property string sectionId: sectionCard.sectionId
                                                        width: secInner.width
                                                        radius: 10
                                                        color: Theme.glassEnabled ? Theme.chipFillHover : Theme.bg
                                                        border.color: Theme.chipFillHover
                                                        border.width: 1
                                                        implicitHeight: modCol.implicitHeight + 14
                                                        opacity: BarConfig.isModuleHidden(moduleId) ? 0.72 : 1
                                                        Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }

                                                        property var meta: BarConfig.moduleMeta[moduleId] || ({ name: moduleId, icon: "󰘔" })
                                                        property bool isHidden: BarConfig.isModuleHidden(moduleId)
                                                        property int secLen: ((BarConfig.moduleOrder && BarConfig.moduleOrder[sectionId]) ? BarConfig.moduleOrder[sectionId].length : 0)

                                                        Column {
                                                            id: modCol
                                                            anchors.left: parent.left
                                                            anchors.right: parent.right
                                                            anchors.top: parent.top
                                                            anchors.margins: 7
                                                            spacing: 6

                                                            Row {
                                                                width: parent.width
                                                                spacing: 6

                                                                Rectangle {
                                                                    width: 28; height: 28; radius: 7
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    color: visMouse.containsMouse ? Theme.chipFill : Theme.chipFillHover
                                                                    border.color: moduleCard.isHidden ? Theme.fgMuted : Theme.accent
                                                                    border.width: 1
                                                                    Text {
                                                                        anchors.centerIn: parent
                                                                        text: moduleCard.isHidden ? "󰈉" : "󰈈"
                                                                        color: moduleCard.isHidden ? Theme.fgMuted : Theme.accent
                                                                        font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale)}
                                                                    MouseArea {
                                                                        id: visMouse
                                                                        anchors.fill: parent
                                                                        hoverEnabled: true
                                                                        cursorShape: Qt.PointingHandCursor
                                                                        onClicked: BarConfig.setModuleHidden(moduleCard.moduleId, !moduleCard.isHidden)
                                                                    }
                                                                }

                                                                Text {
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    text: moduleCard.meta.icon
                                                                    color: moduleCard.isHidden ? Theme.fgMuted : Theme.fg
                                                                    font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale)}

                                                                Text {
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    width: Math.max(20, parent.width - 108)
                                                                    text: moduleCard.meta.name
                                                                    color: moduleCard.isHidden ? Theme.fgMuted : Theme.fg
                                                                    font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                                                                    elide: Text.ElideRight
                                                                }

                                                                Rectangle {
                                                                    width: 26; height: 26; radius: 6
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    color: upMouse.containsMouse ? Theme.chipFill : "transparent"
                                                                    opacity: moduleCard.index > 0 ? 1 : 0.35
                                                                    Text { anchors.centerIn: parent; text: "󰁝"; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)}
                                                                    MouseArea {
                                                                        id: upMouse; anchors.fill: parent; hoverEnabled: true
                                                                        cursorShape: moduleCard.index > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                                        enabled: moduleCard.index > 0
                                                                        onClicked: BarConfig.moveModule(moduleCard.moduleId, -1)
                                                                    }
                                                                }

                                                                Rectangle {
                                                                    width: 26; height: 26; radius: 6
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    color: downMouse.containsMouse ? Theme.chipFill : "transparent"
                                                                    opacity: moduleCard.index < moduleCard.secLen - 1 ? 1 : 0.35
                                                                    Text { anchors.centerIn: parent; text: "󰁅"; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)}
                                                                    MouseArea {
                                                                        id: downMouse; anchors.fill: parent; hoverEnabled: true
                                                                        cursorShape: moduleCard.index < moduleCard.secLen - 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                                        enabled: moduleCard.index < moduleCard.secLen - 1
                                                                        onClicked: BarConfig.moveModule(moduleCard.moduleId, 1)
                                                                    }
                                                                }
                                                            }

                                                            Item {
                                                                width: parent.width
                                                                height: sectionGrid.implicitHeight

                                                                CCTileGrid {
                                                                    id: sectionGrid
                                                                    anchors.top: parent.top
                                                                    width: parent.width
                                                                    minTileWidth: 48
                                                                    tileHeight: 28
                                                                        model: [
                                                                            { id: "left", icon: BarConfig.vertical ? "↑" : "󰉢", label: BarConfig.sectionLabel("left") },
                                                                            { id: "center", icon: "󰘞", label: BarConfig.sectionLabel("center") },
                                                                            { id: "right", icon: BarConfig.vertical ? "↓" : "󰉣", label: BarConfig.sectionLabel("right") }
                                                                        ]
                                                                        tileDelegate: Rectangle {
                                                                            id: sectionButton
                                                                            required property var modelData
                                                                            Layout.preferredWidth: sectionGrid.tileWidth
                                                                            Layout.preferredHeight: sectionGrid.tileHeight
                                                                            width: sectionGrid.tileWidth
                                                                            height: sectionGrid.tileHeight
                                                                            radius: 14
                                                                            property bool active: moduleCard.sectionId === modelData.id
                                                                            color: (active || secBtnMouse.containsMouse) ? Theme.emphasis(active, false, secBtnMouse.containsMouse) : Theme.chipFillHover
                                                                            border.color: active ? Theme.accent : Theme.chipFillHover
                                                                            border.width: 1
                                                                            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                                                                            Row {
                                                                                anchors.centerIn: parent
                                                                                spacing: 4
                                                                                Text { text: sectionButton.modelData.icon; color: sectionButton.active ? Theme.accentInk : Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                                                Text { width: 34; text: sectionButton.modelData.label; color: sectionButton.active ? Theme.accentInk : Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale); elide: Text.ElideRight }
                                                                            }

                                                                            MouseArea {
                                                                                id: secBtnMouse
                                                                                anchors.fill: parent
                                                                                hoverEnabled: true
                                                                                cursorShape: Qt.PointingHandCursor
                                                                                onClicked: {
                                                                                    if (!sectionButton.active) BarConfig.moveModuleToSection(moduleCard.moduleId, sectionButton.modelData.id)
                                                                                }
                                                                            }
                                                                        }
                                                                    }
                                                            }

                                                            Text {
                                                                visible: moduleCard.isHidden
                                                                text: I18n.t("Скрыт на баре", "Hidden on bar")
                                                                color: Theme.fgMuted
                                                                font.family: FontConfig.family
                                                                font.pixelSize: Math.round((9) * FontConfig.scale)}
                                                        }
                                                    }
                                                }

                                                StatusMessage {
                                                    width: parent.width
                                                    visible: ((BarConfig.moduleOrder && BarConfig.moduleOrder[sectionCard.sectionId]) ? BarConfig.moduleOrder[sectionCard.sectionId].length : 0) === 0
                                                    compact: true
                                                    centered: true
                                                    title: I18n.t("Нет модулей", "No modules")
                                                }
                                            }
                                        }
                                    }
                                }

                                Item {
                                    width: parent.width
                                    height: actionsGrid.implicitHeight

                                    CCTileGrid {
                                        id: actionsGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: 120
                                        tileHeight: 76
                                        model: ["mini", "reset"]
                                        tileDelegate: CCTile {
                                            required property var modelData
                                            required property int index
                                            keyboardFocused: pageBar.gridNavigation.isFocused(actionsGrid, index)
                                            Layout.preferredWidth: actionsGrid.tileWidth
                                            Layout.preferredHeight: actionsGrid.tileHeight
                                            width: actionsGrid.tileWidth
                                            height: actionsGrid.tileHeight
                                            active: modelData === "mini" && BarConfig.compact
                                            icon: modelData === "mini" ? "󰪞" : "󰑓"
                                            text: modelData === "mini" ? I18n.t("Мини-статистика", "Compact stats") : I18n.t("Сбросить", "Reset")
                                            subtext: modelData === "mini" ? I18n.t("звук · нагрузка · вайфай", "sound · load · Wi-Fi") : I18n.t("порядок и видимость", "order and visibility")
                                            onClicked: {
                                                if (modelData === "mini") BarConfig.setCompact(!BarConfig.compact)
                                                else BarConfig.resetModuleLayout()
                                            }
                                        }
                                    }
                                }
                            }
                        }
