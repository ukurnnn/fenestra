import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageBar
    property var cc: null
                            anchors.fill: parent
                            opacity: cc.currentPage === "bar" ? 1 : 0
                            visible: opacity > 0
                            transform: Translate {
                                y: cc.currentPage === "bar" ? 0 : 10
                                Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            }
                            Behavior on opacity { NumberAnimation { duration: cc.currentPage === "bar" ? 200 : 120; easing.type: Easing.OutCubic } }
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
                                    text: "Стиль бара"
                                    color: Theme.fg
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 14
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
                                            { id: "islands", icon: "󰕰", label: "Островки", note: "По секциям" },
                                            { id: "dynamic", icon: "󰝰", label: "Dynamic Island", note: "Центр, растёт в обе стороны" },
                                            { id: "monolithic", icon: "󰘔", label: "Монолитный", note: "Плавающий" },
                                            { id: "full", icon: "󰍹", label: "На всю ширину", note: "От края до края" }
                                        ]
                                        tileDelegate: CCTile {
                                            required property var modelData
                                            required property int index
                                            Layout.preferredWidth: styleGrid.tileWidth
                                            Layout.preferredHeight: styleGrid.tileHeight
                                            width: styleGrid.tileWidth
                                            height: styleGrid.tileHeight
                                            keyboardFocused: cc.navZone === "content" && cc.currentPage === "bar" && cc.contentFocusIndex === index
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
                                    text: "Текущий режим: " + (BarConfig.style === "full" ? "монолитный на всю ширину (от края до края)" : (BarConfig.style === "monolithic" ? "монолитный (плавающий)" : (BarConfig.style === "dynamic" ? "Dynamic Island (по центру, растёт в обе стороны)" : "островки")))
                                    color: Theme.fgMuted
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                }

                                Rectangle { width: parent.width; height: 1; color: Theme.chipFill }

                                Text {
                                    text: "Модули бара"
                                    color: Theme.fg
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 14
                                    font.bold: true
                                }

                                Text {
                                    width: parent.width
                                    text: "Расположение как на баре: слева, центр, справа. Меняйте секцию, порядок и видимость — изменения применяются сразу."
                                    color: Theme.fgMuted
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 10
                                    wrapMode: Text.WordWrap
                                }

                                Rectangle {
                                    width: parent.width
                                    radius: 12
                                    color: Theme.glassEnabled && !Theme.obsidianActive ? Theme.chipFill : Theme.bg
                                    border.color: Theme.chipFillHover
                                    implicitHeight: barPreviewHint.implicitHeight + 16

                                    Text {
                                        id: barPreviewHint
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        horizontalAlignment: Text.AlignHCenter
                                        text: "󰉢  Слева      ·      󰘞  Центр      ·      󰉣  Справа"
                                        color: Theme.fgMuted
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                }

                                Row {
                                    id: modulesBoard
                                    width: parent.width
                                    spacing: 12

                                    Repeater {
                                        model: [
                                            { id: "left", title: "Слева", icon: "󰉢" },
                                            { id: "center", title: "Центр", icon: "󰘞" },
                                            { id: "right", title: "Справа", icon: "󰉣" }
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
                                                        Text { text: sectionCard.modelData.icon; color: Theme.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13 }
                                                        Text { text: sectionCard.modelData.title; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true }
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
                                                        color: Theme.glassEnabled && !Theme.obsidianActive ? Theme.chipFillHover : Theme.bg
                                                        border.color: Theme.chipFillHover
                                                        border.width: 1
                                                        implicitHeight: modCol.implicitHeight + 14
                                                        opacity: BarConfig.isModuleHidden(moduleId) ? 0.72 : 1
                                                        Behavior on opacity { NumberAnimation { duration: 120 } }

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
                                                                    border.color: isHidden ? Theme.fgMuted : Theme.accent
                                                                    border.width: 1
                                                                    Text {
                                                                        anchors.centerIn: parent
                                                                        text: isHidden ? "󰈉" : "󰈈"
                                                                        color: isHidden ? Theme.fgMuted : Theme.accent
                                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13
                                                                    }
                                                                    MouseArea {
                                                                        id: visMouse
                                                                        anchors.fill: parent
                                                                        hoverEnabled: true
                                                                        cursorShape: Qt.PointingHandCursor
                                                                        onClicked: BarConfig.setModuleHidden(moduleId, !isHidden)
                                                                    }
                                                                }

                                                                Text {
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    text: moduleCard.meta.icon
                                                                    color: isHidden ? Theme.fgMuted : Theme.fg
                                                                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13
                                                                }

                                                                Text {
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    width: Math.max(20, parent.width - 108)
                                                                    text: moduleCard.meta.name
                                                                    color: isHidden ? Theme.fgMuted : Theme.fg
                                                                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                                                                    elide: Text.ElideRight
                                                                }

                                                                Rectangle {
                                                                    width: 26; height: 26; radius: 6
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    color: upMouse.containsMouse ? Theme.chipFill : "transparent"
                                                                    opacity: index > 0 ? 1 : 0.35
                                                                    Text { anchors.centerIn: parent; text: "󰁝"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                                                                    MouseArea {
                                                                        id: upMouse; anchors.fill: parent; hoverEnabled: true
                                                                        cursorShape: index > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                                        enabled: index > 0
                                                                        onClicked: BarConfig.moveModule(moduleId, -1)
                                                                    }
                                                                }

                                                                Rectangle {
                                                                    width: 26; height: 26; radius: 6
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    color: downMouse.containsMouse ? Theme.chipFill : "transparent"
                                                                    opacity: index < moduleCard.secLen - 1 ? 1 : 0.35
                                                                    Text { anchors.centerIn: parent; text: "󰁅"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                                                                    MouseArea {
                                                                        id: downMouse; anchors.fill: parent; hoverEnabled: true
                                                                        cursorShape: index < moduleCard.secLen - 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                                        enabled: index < moduleCard.secLen - 1
                                                                        onClicked: BarConfig.moveModule(moduleId, 1)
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
                                                                            { id: "left", icon: "󰉢", label: "Слева" },
                                                                            { id: "center", icon: "󰘞", label: "Центр" },
                                                                            { id: "right", icon: "󰉣", label: "Справа" }
                                                                        ]
                                                                        tileDelegate: Rectangle {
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
                                                                            Behavior on color { ColorAnimation { duration: 120 } }

                                                                            Row {
                                                                                anchors.centerIn: parent
                                                                                spacing: 4
                                                                                Text { text: modelData.icon; color: active ? Theme.onAccent : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                                                                                Text { width: 34; text: modelData.label; color: active ? Theme.onAccent : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 9; elide: Text.ElideRight }
                                                                            }

                                                                            MouseArea {
                                                                                id: secBtnMouse
                                                                                anchors.fill: parent
                                                                                hoverEnabled: true
                                                                                cursorShape: Qt.PointingHandCursor
                                                                                onClicked: {
                                                                                    if (!active) BarConfig.moveModuleToSection(moduleId, modelData.id)
                                                                                }
                                                                            }
                                                                        }
                                                                    }
                                                            }

                                                            Text {
                                                                visible: isHidden
                                                                text: "Скрыт на баре"
                                                                color: Theme.fgMuted
                                                                font.family: "JetBrainsMono Nerd Font"
                                                                font.pixelSize: 9
                                                            }
                                                        }
                                                    }
                                                }

                                                StatusMessage {
                                                    width: parent.width
                                                    visible: ((BarConfig.moduleOrder && BarConfig.moduleOrder[sectionCard.sectionId]) ? BarConfig.moduleOrder[sectionCard.sectionId].length : 0) === 0
                                                    compact: true
                                                    centered: true
                                                    title: "Нет модулей"
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 40
                                    radius: 10
                                    color: resetModulesMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                    border.color: Theme.chipFillHover
                                    Behavior on color { ColorAnimation { duration: 150 } }

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 8
                                        Text { text: "󰑓"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                                        Text { text: "Сбросить порядок и видимость модулей"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                                    }

                                    MouseArea {
                                        id: resetModulesMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: BarConfig.resetModuleLayout()
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 44
                                    radius: 10
                                    color: compactMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                    border.color: BarConfig.compact ? Theme.accent : Theme.chipFillHover
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                    Behavior on border.color { ColorAnimation { duration: 150 } }

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 8

                                        Spinner {
                                            size: 14
                                            visible: BarConfig.compact
                                        }

                                        Text {
                                            text: BarConfig.compact ? "󰅖" : "󰕰"
                                            color: BarConfig.compact ? Theme.accent : Theme.fg
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 14
                                        }

                                        Text {
                                            text: "Уменьшенный стиль модулей"
                                            color: Theme.fg
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 12
                                        }
                                    }

                                    MouseArea {
                                        id: compactMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: BarConfig.setCompact(!BarConfig.compact)
                                    }
                                }
                            }
                        }
