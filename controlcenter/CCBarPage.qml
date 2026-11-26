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
                            transform: Translate { x: cc.currentPage === "bar" ? 0 : 12 }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }
                            clip: true
                            contentWidth: width
                            contentHeight: barCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: barCol
                                width: parent.width
                                spacing: 14

                                Text {
                                    text: "Стиль бара"
                                    color: Theme.fg
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 14
                                    font.bold: true
                                }

                                Item {
                                    width: parent.width
                                    readonly property int rows: Math.ceil(3 / styleTiles.cols)
                                    height: rows * 84 + Math.max(0, rows - 1) * 10

                                    // qmllint disable Quick.layout-positioning
                                    GridLayout {
                                        id: styleTiles
                                        anchors.top: parent.top
                                        width: parent.width
                                        readonly property int minTileW: 112
                                        readonly property int tileH: 84
                                        readonly property int gap: 10
                                        readonly property int cols: Math.max(1, Math.min(3, Math.floor((width + gap) / (minTileW + gap))))
                                        readonly property real tileW: (width - (cols - 1) * gap) / cols
                                        columns: cols
                                        columnSpacing: gap
                                        rowSpacing: gap

                                        Rectangle {
                                            width: styleTiles.tileW; height: styleTiles.tileH
                                            radius: 14
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "bar" && cc.contentFocusIndex === 0
                                            color: (BarConfig.style === "islands" || islandsMouse.containsMouse) ? Theme.accent : Theme.surface
                                            border.color: kbdFocused ? Theme.accent2 : (BarConfig.style === "islands" ? Theme.accent : Theme.surface1)
                                            border.width: kbdFocused ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: 180 } }
                                            Behavior on border.color { ColorAnimation { duration: 180 } }

                                            Column {
                                                visible: styleTiles.tileW < 150
                                                anchors.centerIn: parent
                                                spacing: 4
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰕰"; color: BarConfig.style === "islands" ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20 }
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; width: 100; horizontalAlignment: Text.AlignHCenter; text: "Островки"; color: BarConfig.style === "islands" ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                            }
                                            Row {
                                                visible: styleTiles.tileW >= 150
                                                anchors.fill: parent
                                                anchors.leftMargin: 12; anchors.rightMargin: 12
                                                spacing: 8
                                                Text { anchors.verticalCenter: parent.verticalCenter; width: 24; text: "󰕰"; color: BarConfig.style === "islands" ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 24 }
                                                Text { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 32; text: "Островки"; color: BarConfig.style === "islands" ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                            }

                                            MouseArea {
                                                id: islandsMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: BarConfig.setStyle("islands")
                                            }
                                        }

                                        Rectangle {
                                            width: styleTiles.tileW; height: styleTiles.tileH
                                            radius: 14
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "bar" && cc.contentFocusIndex === 1
                                            color: (BarConfig.style === "monolithic" || monoMouse.containsMouse) ? Theme.accent : Theme.surface
                                            border.color: kbdFocused ? Theme.accent2 : (BarConfig.style === "monolithic" ? Theme.accent : Theme.surface1)
                                            border.width: kbdFocused ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: 180 } }
                                            Behavior on border.color { ColorAnimation { duration: 180 } }

                                            Column {
                                                visible: styleTiles.tileW < 150
                                                anchors.centerIn: parent
                                                spacing: 4
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰘔"; color: BarConfig.style === "monolithic" ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20 }
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; width: 100; horizontalAlignment: Text.AlignHCenter; text: "Монолитный"; color: BarConfig.style === "monolithic" ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "плавающий"; color: BarConfig.style === "monolithic" ? Theme.bg : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 9 }
                                            }
                                            Row {
                                                visible: styleTiles.tileW >= 150
                                                anchors.fill: parent
                                                anchors.leftMargin: 12; anchors.rightMargin: 12
                                                spacing: 8
                                                Text { anchors.verticalCenter: parent.verticalCenter; width: 24; text: "󰘔"; color: BarConfig.style === "monolithic" ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 24 }
                                                Column {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 32
                                                    spacing: 2
                                                    Text { width: parent.width; text: "Монолитный"; color: BarConfig.style === "monolithic" ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                                    Text { width: parent.width; text: "плавающий"; color: BarConfig.style === "monolithic" ? Theme.bg : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight }
                                                }
                                            }

                                            MouseArea {
                                                id: monoMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: BarConfig.setStyle("monolithic")
                                            }
                                        }

                                        Rectangle {
                                            width: styleTiles.tileW; height: styleTiles.tileH
                                            radius: 14
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "bar" && cc.contentFocusIndex === 2
                                            color: (BarConfig.style === "full" || fullMouse.containsMouse) ? Theme.accent : Theme.surface
                                            border.color: kbdFocused ? Theme.accent2 : (BarConfig.style === "full" ? Theme.accent : Theme.surface1)
                                            border.width: kbdFocused ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: 180 } }
                                            Behavior on border.color { ColorAnimation { duration: 180 } }

                                            Column {
                                                visible: styleTiles.tileW < 150
                                                anchors.centerIn: parent
                                                spacing: 4
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰍹"; color: BarConfig.style === "full" ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20 }
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; width: 100; horizontalAlignment: Text.AlignHCenter; text: "На всю ширину"; color: BarConfig.style === "full" ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "от края до края"; color: BarConfig.style === "full" ? Theme.bg : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 9 }
                                            }
                                            Row {
                                                visible: styleTiles.tileW >= 150
                                                anchors.fill: parent
                                                anchors.leftMargin: 12; anchors.rightMargin: 12
                                                spacing: 8
                                                Text { anchors.verticalCenter: parent.verticalCenter; width: 24; text: "󰍹"; color: BarConfig.style === "full" ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 24 }
                                                Column {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 32
                                                    spacing: 2
                                                    Text { width: parent.width; text: "На всю ширину"; color: BarConfig.style === "full" ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                                    Text { width: parent.width; text: "от края до края"; color: BarConfig.style === "full" ? Theme.bg : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight }
                                                }
                                            }

                                            MouseArea {
                                                id: fullMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: BarConfig.setStyle("full")
                                            }
                                        }
                                    }
                                    // qmllint enable Quick.layout-positioning
                                }

                                Text {
                                    width: parent.width
                                    text: "Текущий режим: " + (BarConfig.style === "full" ? "монолитный на всю ширину (от края до края)" : (BarConfig.style === "monolithic" ? "монолитный (плавающий)" : "островки"))
                                    color: Theme.fgMuted
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                }

                                Rectangle { width: parent.width; height: 1; color: Theme.surface }

                                Text {
                                    text: "Пресеты"
                                    color: Theme.fg
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 14
                                    font.bold: true
                                }

                                Item {
                                    width: parent.width
                                    readonly property int rows: Math.ceil(presetRep.count / presetTiles.cols)
                                    height: rows * 58 + Math.max(0, rows - 1) * 10

                                    GridLayout {
                                        id: presetTiles
                                        anchors.top: parent.top
                                        width: parent.width
                                        readonly property int minTileW: 176
                                        readonly property int tileH: 58
                                        readonly property int gap: 10
                                        readonly property int cols: Math.max(1, Math.min(presetRep.count, Math.floor((width + gap) / (minTileW + gap))))
                                        readonly property real tileW: (width - (cols - 1) * gap) / cols
                                        columns: cols
                                        columnSpacing: gap
                                        rowSpacing: gap

                                        Repeater {
                                            id: presetRep
                                            model: { var _u = BarConfig.userPresets; var _a = BarConfig.activePreset; return BarConfig.allPresets() }

                                            delegate: Rectangle {
                                                required property var modelData
                                                required property int index
                                                width: presetTiles.tileW; height: presetTiles.tileH
                                                radius: 14
                                                property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "bar" && cc.contentFocusIndex === index + 3
                                                color: (BarConfig.activePreset === modelData.id || presetMouse.containsMouse) ? Theme.accent : Theme.surface1
                                                border.color: kbdFocused ? Theme.accent2 : (BarConfig.activePreset === modelData.id ? Theme.accent : Theme.surface1)
                                                border.width: kbdFocused ? 2 : 1
                                                Behavior on color { ColorAnimation { duration: 150 } }
                                                Behavior on border.color { ColorAnimation { duration: 150 } }

                                                Row {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 10
                                                    anchors.rightMargin: 10
                                                    spacing: 10

                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: BarConfig.activePreset === modelData.id ? "󰄬" : (modelData.style === "islands" ? "󰕰" : (modelData.style === "full" ? "󰍹" : "󰘔"))
                                                        color: BarConfig.activePreset === modelData.id ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 14
                                                    }

                                                    Column {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: parent.width - 40
                                                        spacing: 1

                                                        Text {
                                                            width: parent.width
                                                            text: modelData.name
                                                            color: BarConfig.activePreset === modelData.id ? Theme.bg : Theme.fg
                                                            font.family: "JetBrainsMono Nerd Font"
                                                            font.pixelSize: 12
                                                            elide: Text.ElideRight
                                                        }

                                                        Text {
                                                            width: parent.width
                                                            text: modelData.style === "full" ? "Монолитный (на всю ширину)" : (modelData.style === "monolithic" ? "Монолитный (плавающий)" : "Островки")
                                                            color: BarConfig.activePreset === modelData.id ? Theme.bg : Theme.fgMuted
                                                            font.family: "JetBrainsMono Nerd Font"
                                                            font.pixelSize: 10
                                                            elide: Text.ElideRight
                                                        }
                                                    }
                                                }

                                                MouseArea {
                                                    id: presetMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: BarConfig.applyPreset(modelData.id)
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 44
                                    radius: 10
                                    property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "bar" && cc.contentFocusIndex === BarConfig.allPresets().length + 3
                                    color: savePresetMouse.containsMouse ? Theme.accent : Theme.surface
                                    border.color: kbdFocused ? Theme.accent : Theme.surface1
                                    border.width: kbdFocused ? 2 : 1
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                    Behavior on border.color { ColorAnimation { duration: 150 } }

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 8
                                        Text { text: "󰆓"; color: savePresetMouse.containsMouse ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                                        Text { text: "Сохранить текущий как мой пресет"; color: savePresetMouse.containsMouse ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                                    }

                                    MouseArea {
                                        id: savePresetMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: BarConfig.saveCurrentAsMyPreset()
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: "«Островки» — базовый пресет. Переключение стиля применяется сразу и сохраняется."
                                    color: Theme.fgMuted
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 10
                                    wrapMode: Text.WordWrap
                                }

                                Rectangle { width: parent.width; height: 1; color: Theme.surface }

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
                                    color: Theme.bg
                                    border.color: Theme.surface1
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
                                    spacing: 8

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
                                            width: (modulesBoard.width - 16) / 3
                                            radius: 12
                                            color: Theme.surface
                                            border.color: Theme.surface1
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
                                                    color: Theme.surface1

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
                                                        color: Theme.bg
                                                        border.color: Theme.surface1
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
                                                                    color: visMouse.containsMouse ? Theme.surface : Theme.surface1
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
                                                                    color: upMouse.containsMouse ? Theme.surface : "transparent"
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
                                                                    color: downMouse.containsMouse ? Theme.surface : "transparent"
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
                                                                readonly property int rows: Math.ceil(sectionRep.count / sectionTiles.cols)
                                                                height: rows * 28 + Math.max(0, rows - 1) * 10

                                                                GridLayout {
                                                                    id: sectionTiles
                                                                    anchors.top: parent.top
                                                                    width: parent.width
                                                                    readonly property int minTileW: 60
                                                                    readonly property int tileH: 28
                                                                    readonly property int gap: 10
                                                                    readonly property int cols: Math.max(1, Math.min(sectionRep.count, Math.floor((width + gap) / (minTileW + gap))))
                                                                    readonly property real tileW: (width - (cols - 1) * gap) / cols
                                                                    columns: cols
                                                                    columnSpacing: gap
                                                                    rowSpacing: gap

                                                                    Repeater {
                                                                        id: sectionRep
                                                                        model: [
                                                                            { id: "left", icon: "󰉢", label: "Слева" },
                                                                            { id: "center", icon: "󰘞", label: "Центр" },
                                                                            { id: "right", icon: "󰉣", label: "Справа" }
                                                                        ]
                                                                        delegate: Rectangle {
                                                                            required property var modelData
                                                                            width: sectionTiles.tileW; height: sectionTiles.tileH
                                                                            radius: 14
                                                                            property bool active: moduleCard.sectionId === modelData.id
                                                                            color: (active || secBtnMouse.containsMouse) ? Theme.accent : Theme.surface1
                                                                            border.color: active ? Theme.accent : Theme.surface1
                                                                            border.width: 1
                                                                            Behavior on color { ColorAnimation { duration: 120 } }

                                                                            Row {
                                                                                anchors.centerIn: parent
                                                                                spacing: 4
                                                                                Text { text: modelData.icon; color: active ? Theme.bg : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                                                                                Text { width: 34; text: modelData.label; color: active ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 9; elide: Text.ElideRight }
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

                                                Text {
                                                    width: parent.width
                                                    visible: ((BarConfig.moduleOrder && BarConfig.moduleOrder[sectionCard.sectionId]) ? BarConfig.moduleOrder[sectionCard.sectionId].length : 0) === 0
                                                    text: "Нет модулей"
                                                    color: Theme.fgMuted
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 10
                                                    horizontalAlignment: Text.AlignHCenter
                                                    topPadding: 6
                                                    bottomPadding: 6
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 40
                                    radius: 10
                                    color: resetModulesMouse.containsMouse ? Theme.surface1 : Theme.surface
                                    border.color: Theme.surface1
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
                            }
                        }
