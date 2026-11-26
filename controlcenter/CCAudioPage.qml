import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
                            id: pageAudio
    property var cc: null
                            anchors.fill: parent
                            opacity: cc.currentPage === "audio" ? 1 : 0
                            visible: opacity > 0
                            transform: Translate { x: cc.currentPage === "audio" ? 0 : 12 }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }
                            clip: true
                            contentWidth: width
                            contentHeight: audioCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: audioCol
                                width: parent.width
                                spacing: 12
                                Rectangle {
                                    width: parent.width
                                    radius: 14
                                    color: Theme.surface
                                    implicitHeight: npContent.implicitHeight + 24
                                    border.color: cc.mediaPlaying ? Theme.accent : Theme.surface1
                                    border.width: 1

                                    Row {
                                        id: npContent
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 12
                                        spacing: 14

                                        Rectangle {
                                            width: 88
                                            height: 88
                                            radius: 12
                                            color: Theme.bg
                                            clip: true
                                            border.color: Theme.surface1
                                            border.width: cc.mediaArt === "" ? 1 : 0

                                            Image {
                                                anchors.fill: parent
                                                source: cc.mediaArt
                                                fillMode: Image.PreserveAspectCrop
                                                visible: cc.mediaArt !== ""
                                                asynchronous: true
                                            }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰎈"
                                                color: Theme.fgMuted
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 30
                                                visible: cc.mediaArt === ""
                                            }
                                        }

                                        Column {
                                            width: parent.width - 102
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 6

                                            Row {
                                                width: parent.width
                                                spacing: 6

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: cc.mediaPlaying ? "󰝚" : "󰎇"
                                                    color: cc.mediaPlaying ? Theme.green : Theme.fgMuted
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 11
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: cc.mediaPlaying ? "Сейчас играет" : "Медиа"
                                                    color: Theme.fgMuted
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 11
                                                }
                                            }

                                            Text {
                                                width: parent.width
                                                text: cc.mediaTitle !== "" ? cc.mediaTitle : "Ничего не играет"
                                                color: Theme.fg
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 14
                                                font.bold: true
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                width: parent.width
                                                text: cc.mediaArtist !== "" ? cc.mediaArtist : "Выберите трек в плеере"
                                                color: Theme.fgMuted
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 11
                                                elide: Text.ElideRight
                                            }

                                            Row {
                                                spacing: 8
                                                topPadding: 4

                                                Rectangle {
                                                    width: 32; height: 32; radius: 16
                                                    color: npPrevM.containsMouse ? Theme.surface1 : Theme.bg
                                                    Behavior on color { ColorAnimation { duration: 150 } }
                                                    Text { anchors.centerIn: parent; text: "󰒮"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                                                    MouseArea { id: npPrevM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (cc.player && cc.player.canGoPrevious !== false) cc.player.previous() } }
                                                }

                                                Rectangle {
                                                    width: 36; height: 36; radius: 18
                                                    color: npPlayM.containsMouse ? Theme.accent2 : Theme.accent
                                                    Behavior on color { ColorAnimation { duration: 150 } }
                                                    Text { anchors.centerIn: parent; text: cc.mediaPlaying ? "󰏤" : "󰐊"; color: Theme.bg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
                                                    MouseArea { id: npPlayM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (cc.player) cc.player.togglePlaying() } }
                                                }

                                                Rectangle {
                                                    width: 32; height: 32; radius: 16
                                                    color: npNextM.containsMouse ? Theme.surface1 : Theme.bg
                                                    Behavior on color { ColorAnimation { duration: 150 } }
                                                    Text { anchors.centerIn: parent; text: "󰒭"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                                                    MouseArea { id: npNextM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (cc.player && cc.player.canGoNext !== false) cc.player.next() } }
                                                }

                                                Rectangle {
                                                    height: 30
                                                    width: openPlayerLabel.implicitWidth + 18
                                                    radius: 15
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: npOpenM.containsMouse ? Theme.surface1 : "transparent"
                                                    border.color: Theme.surface1
                                                    border.width: 1
                                                    Behavior on color { ColorAnimation { duration: 150 } }
                                                    Behavior on border.color { ColorAnimation { duration: 150 } }

                                                    Text {
                                                        id: openPlayerLabel
                                                        anchors.centerIn: parent
                                                        text: "󰐾  Плеер"
                                                        color: Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 11
                                                    }

                                                    MouseArea { id: npOpenM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cc.openAndClose(cc.playerPopup) }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width; radius: 12; color: Theme.surface
                                    implicitHeight: outCol.implicitHeight + 20
                                    Column {
                                        id: outCol
                                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                                        Row {
                                            width: parent.width; spacing: 8
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: cc && cc.sinkAudio && cc.sinkAudio.muted ? "󰝟" : "󰕾"
                                                color: cc && cc.sinkAudio && cc.sinkAudio.muted ? Theme.red : Theme.accent
                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                                                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: { if (cc && cc.sinkAudio) cc.sinkAudio.muted = !cc.sinkAudio.muted } }
                                            }
                                            Column {
                                                width: parent.width - 70; spacing: 2
                                                Text { width: parent.width; text: cc.nodeName(cc.sink); color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; elide: Text.ElideRight }
                                                Text { text: "Вывод"; color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                                            }
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: (cc && cc.sinkAudio) ? Math.round(cc.sinkAudio.volume * 100) + "%" : "--"; color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                                        }
                                        Item {
                                            width: parent.width; height: 18
                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: Theme.bg
                                                Rectangle { width: parent.width * Math.max(0, Math.min(1, (cc && cc.sinkAudio ? cc.sinkAudio.volume : 0))); height: parent.height; radius: 3; color: cc && cc.sinkAudio && cc.sinkAudio.muted ? Theme.fgMuted : Theme.accent; Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } } }
                                            }
                                            MouseArea {
                                                anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                                onPressed: (mouse) => { if (cc && cc.sinkAudio) cc.sinkAudio.volume = Math.max(0, Math.min(1, mouse.x / width)) }
                                                onPositionChanged: (mouse) => { if (pressed && cc && cc.sinkAudio) cc.sinkAudio.volume = Math.max(0, Math.min(1, mouse.x / width)) }
                                                onWheel: (wheel) => { if (!(cc && cc.sinkAudio)) return; var step = 0.05; if (cc && cc.sinkAudio) cc.sinkAudio.volume = Math.max(0, Math.min(1, cc.sinkAudio.volume + (wheel.angleDelta.y > 0 ? step : -step))) }
                                            }
                                        }
                                        Column {
                                            width: parent.width; spacing: 4; visible: cc.headphoneBatteries.length > 0
                                            Repeater {
                                                model: cc.headphoneBatteries
                                                delegate: Row {
                                                    required property var modelData
                                                    width: outCol.width; spacing: 8
                                                    Text { text: cc.batteryIcon(modelData.percent); color: cc.batteryColor(modelData.percent); font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                                                    Text { width: parent.width - 90; text: modelData.name; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; elide: Text.ElideRight }
                                                    Text { text: modelData.percent + "%"; color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11 }
                                                }
                                            }
                                        }
                                        Item {
                                            width: parent.width
                                            visible: cc.outputNodes().length > 0
                                            readonly property int rows: Math.ceil(outNodesRep.count / outTiles.cols)
                                            height: rows * 68 + Math.max(0, rows - 1) * 10
                                            GridLayout {
                                                id: outTiles
                                                anchors.top: parent.top
                                                width: parent.width
                                                readonly property int minTileW: 112
                                                readonly property int tileH: 68
                                                readonly property int gap: 10
                                                readonly property int cols: Math.max(1, Math.min(outNodesRep.count, Math.floor((width + gap) / (minTileW + gap))))
                                                readonly property real tileW: (width - (cols - 1) * gap) / cols
                                                columns: cols
                                                columnSpacing: gap
                                                rowSpacing: gap
                                                Repeater {
                                                    id: outNodesRep
                                                    model: cc.outputNodes()
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        width: outTiles.tileW; height: outTiles.tileH; radius: 14
                                                        color: ((cc.sink && cc.sink === modelData) || devMouse.containsMouse) ? Theme.accent : Theme.bg
                                                        border.color: (cc.sink && cc.sink === modelData) ? Theme.accent : Theme.surface1; border.width: 1
                                                        Behavior on color { ColorAnimation { duration: 150 } }
                                                        Behavior on border.color { ColorAnimation { duration: 150 } }
                                                        Column {
                                                            visible: outTiles.tileW < 150
                                                            anchors.centerIn: parent
                                                            spacing: 6
                                                            Text {
                                                                anchors.horizontalCenter: parent.horizontalCenter
                                                                text: (cc.sink && cc.sink === modelData) ? "󰄬" : "󰓃"
                                                                color: ((cc.sink && cc.sink === modelData) || devMouse.containsMouse) ? Theme.bg : Theme.fgMuted
                                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20
                                                            }
                                                            Text {
                                                                anchors.horizontalCenter: parent.horizontalCenter
                                                                width: 96; horizontalAlignment: Text.AlignHCenter
                                                                text: cc.nodeName(modelData)
                                                                color: ((cc.sink && cc.sink === modelData) || devMouse.containsMouse) ? Theme.bg : Theme.fg
                                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; elide: Text.ElideRight
                                                            }
                                                        }
                                                        Row {
                                                            visible: outTiles.tileW >= 150
                                                            anchors.fill: parent
                                                            anchors.leftMargin: 14; anchors.rightMargin: 14
                                                            spacing: 10
                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                width: 24
                                                                text: (cc.sink && cc.sink === modelData) ? "󰄬" : "󰓃"
                                                                color: ((cc.sink && cc.sink === modelData) || devMouse.containsMouse) ? Theme.bg : Theme.fgMuted
                                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 24
                                                            }
                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                width: parent.width - 34
                                                                text: cc.nodeName(modelData)
                                                                color: ((cc.sink && cc.sink === modelData) || devMouse.containsMouse) ? Theme.bg : Theme.fg
                                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; elide: Text.ElideRight
                                                            }
                                                        }
                                                        MouseArea { id: devMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cc.setDefaultSink(modelData) }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width; radius: 12; color: Theme.surface
                                    implicitHeight: inCol.implicitHeight + 20
                                    Column {
                                        id: inCol
                                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                                        Row {
                                            width: parent.width; spacing: 8
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: cc && cc.sourceAudio && cc.sourceAudio.muted ? "󰍭" : "󰍬"
                                                color: cc && cc.sourceAudio && cc.sourceAudio.muted ? Theme.red : Theme.accent
                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                                                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: { Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_SOURCE@", "toggle"]) } }
                                            }
                                            Column {
                                                width: parent.width - 70; spacing: 2
                                                Text { width: parent.width; text: cc.nodeName(cc.source); color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; elide: Text.ElideRight }
                                                Text { text: "Микрофон"; color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                                            }
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: (cc && cc.sourceAudio) ? Math.round(cc.sourceAudio.volume * 100) + "%" : "--"; color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                                        }
                                        Item {
                                            width: parent.width; height: 18
                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: Theme.bg
                                                Rectangle { width: parent.width * Math.max(0, Math.min(1, (cc && cc.sourceAudio ? cc.sourceAudio.volume : 0))); height: parent.height; radius: 3; color: cc && cc.sourceAudio && cc.sourceAudio.muted ? Theme.fgMuted : Theme.green; Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } } }
                                            }
                                            MouseArea {
                                                anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                                onPressed: (mouse) => { if (cc && cc.sourceAudio) cc.sourceAudio.volume = Math.max(0, Math.min(1, mouse.x / width)) }
                                                onPositionChanged: (mouse) => { if (pressed && cc && cc.sourceAudio) cc.sourceAudio.volume = Math.max(0, Math.min(1, mouse.x / width)) }
                                                onWheel: (wheel) => { if (!(cc && cc.sourceAudio)) return; var step = 0.05; if (cc && cc.sourceAudio) cc.sourceAudio.volume = Math.max(0, Math.min(1, cc.sourceAudio.volume + (wheel.angleDelta.y > 0 ? step : -step))) }
                                            }
                                        }
                                        Item {
                                            width: parent.width
                                            visible: cc.inputNodes().length > 0
                                            readonly property int rows: Math.ceil(inNodesRep.count / inTiles.cols)
                                            height: rows * 68 + Math.max(0, rows - 1) * 10
                                            GridLayout {
                                                id: inTiles
                                                anchors.top: parent.top
                                                width: parent.width
                                                readonly property int minTileW: 112
                                                readonly property int tileH: 68
                                                readonly property int gap: 10
                                                readonly property int cols: Math.max(1, Math.min(inNodesRep.count, Math.floor((width + gap) / (minTileW + gap))))
                                                readonly property real tileW: (width - (cols - 1) * gap) / cols
                                                columns: cols
                                                columnSpacing: gap
                                                rowSpacing: gap
                                                Repeater {
                                                    id: inNodesRep
                                                    model: cc.inputNodes()
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        width: inTiles.tileW; height: inTiles.tileH; radius: 14
                                                        color: ((cc.source && cc.source === modelData) || inDevMouse.containsMouse) ? Theme.accent : Theme.bg
                                                        border.color: (cc.source && cc.source === modelData) ? Theme.accent : Theme.surface1; border.width: 1
                                                        Behavior on color { ColorAnimation { duration: 150 } }
                                                        Behavior on border.color { ColorAnimation { duration: 150 } }
                                                        Column {
                                                            visible: inTiles.tileW < 150
                                                            anchors.centerIn: parent
                                                            spacing: 6
                                                            Text {
                                                                anchors.horizontalCenter: parent.horizontalCenter
                                                                text: (cc.source && cc.source === modelData) ? "󰄬" : "󰍬"
                                                                color: ((cc.source && cc.source === modelData) || inDevMouse.containsMouse) ? Theme.bg : Theme.fgMuted
                                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20
                                                            }
                                                            Text {
                                                                anchors.horizontalCenter: parent.horizontalCenter
                                                                width: 96; horizontalAlignment: Text.AlignHCenter
                                                                text: cc.nodeName(modelData)
                                                                color: ((cc.source && cc.source === modelData) || inDevMouse.containsMouse) ? Theme.bg : Theme.fg
                                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; elide: Text.ElideRight
                                                            }
                                                        }
                                                        Row {
                                                            visible: inTiles.tileW >= 150
                                                            anchors.fill: parent
                                                            anchors.leftMargin: 14; anchors.rightMargin: 14
                                                            spacing: 10
                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                width: 24
                                                                text: (cc.source && cc.source === modelData) ? "󰄬" : "󰍬"
                                                                color: ((cc.source && cc.source === modelData) || inDevMouse.containsMouse) ? Theme.bg : Theme.fgMuted
                                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 24
                                                            }
                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                width: parent.width - 34
                                                                text: cc.nodeName(modelData)
                                                                color: ((cc.source && cc.source === modelData) || inDevMouse.containsMouse) ? Theme.bg : Theme.fg
                                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; elide: Text.ElideRight
                                                            }
                                                        }
                                                        MouseArea { id: inDevMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cc.setDefaultSource(modelData) }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width; radius: 12; color: Theme.surface
                                    implicitHeight: appMixCol.implicitHeight + 20

                                    Column {
                                        id: appMixCol
                                        anchors.fill: parent; anchors.margins: 10; spacing: 8

                                        Text { text: "Приложения"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true }

                                        Text {
                                            visible: cc.streamNodes().length === 0
                                            text: "Нет активных потоков"
                                            color: Theme.fgMuted
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 11
                                        }

                                        Repeater {
                                            model: cc.streamNodes()

                                            delegate: Column {
                                                required property var modelData
                                                width: appMixCol.width
                                                spacing: 4

                                                Row {
                                                    width: parent.width
                                                    spacing: 8

                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: (modelData.audio && modelData.audio.muted) ? "󰝟" : "󰎈"
                                                        color: (modelData.audio && modelData.audio.muted) ? Theme.red : Theme.accent
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 14
                                                        MouseArea {
                                                            anchors.fill: parent; anchors.margins: -6
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: { if (modelData.audio) modelData.audio.muted = !modelData.audio.muted }
                                                        }
                                                    }

                                                    Text {
                                                        width: parent.width - 70
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: cc.streamLabel(modelData)
                                                        color: Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 11
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 40
                                                        horizontalAlignment: Text.AlignRight
                                                        text: modelData.audio ? Math.round(modelData.audio.volume * 100) + "%" : "--"
                                                        color: Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 11
                                                    }
                                                }

                                                Item {
                                                    width: parent.width
                                                    height: 16

                                                    Rectangle {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: parent.width; height: 5; radius: 3
                                                        color: Theme.bg
                                                        Rectangle {
                                                            anchors.left: parent.left
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            width: parent.width * Math.max(0, Math.min(1.5, modelData.audio ? modelData.audio.volume : 0))
                                                            height: parent.height; radius: 3
                                                            color: (modelData.audio && modelData.audio.muted) ? Theme.fgMuted : Theme.accent2
                                                            Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutQuad } }
                                                        }
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent; anchors.margins: -4
                                                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onPressed: (mouse) => { if (modelData.audio) modelData.audio.volume = Math.max(0, Math.min(1.5, mouse.x / width)) }
                                                        onPositionChanged: (mouse) => { if (pressed && modelData.audio) modelData.audio.volume = Math.max(0, Math.min(1.5, mouse.x / width)) }
                                                        onWheel: (wheel) => {
                                                            if (!modelData.audio) return
                                                            var step = 0.05
                                                            modelData.audio.volume = Math.max(0, Math.min(1.5, modelData.audio.volume + (wheel.angleDelta.y > 0 ? step : -step)))
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width; height: 36; radius: 10
                                    color: openAudioMouse.containsMouse ? Theme.surface1 : Theme.surface
                                    border.color: Theme.surface1
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                    Behavior on border.color { ColorAnimation { duration: 150 } }
                                    Text { anchors.centerIn: parent; text: "Открыть аудио-попап"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                                    MouseArea { id: openAudioMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cc.openAndClose(cc.audioPopup) }
                                }
                            }
                        }
