pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
                            id: pageAudio
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageAudio
        groups: [[playerButton], [outputCard], outNodesRep, [inputCard], inNodesRep, [audioButton]]
    }
                            anchors.fill: parent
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
                                    color: Theme.chipFill
                                    implicitHeight: npContent.implicitHeight + 24
                                    border.color: pageAudio.cc.mediaPlaying ? Theme.accent : Theme.chipFillHover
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
                                            border.color: Theme.chipFillHover
                                            border.width: pageAudio.cc.mediaArt === "" ? 1 : 0

                                            Image {
                                                anchors.fill: parent
                                                source: pageAudio.cc.mediaArt
                                                fillMode: Image.PreserveAspectCrop
                                                visible: pageAudio.cc.mediaArt !== ""
                                                asynchronous: true
                                            }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰎈"
                                                color: Theme.fgMuted
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((30) * FontConfig.scale)
                                                visible: pageAudio.cc.mediaArt === ""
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
                                                    text: pageAudio.cc.mediaPlaying ? "󰝚" : "󰎇"
                                                    color: pageAudio.cc.mediaPlaying ? Theme.green : Theme.fgMuted
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((11) * FontConfig.scale)}

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: pageAudio.cc.mediaPlaying ? I18n.t("Сейчас играет", "Now playing") : I18n.t("Медиа", "Media")
                                                    color: Theme.fgMuted
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((11) * FontConfig.scale)}
                                            }

                                            Text {
                                                width: parent.width
                                                text: pageAudio.cc.mediaTitle !== "" ? pageAudio.cc.mediaTitle : I18n.t("Ничего не играет", "Nothing playing")
                                                color: Theme.fg
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((14) * FontConfig.scale)
                                                font.bold: true
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                width: parent.width
                                                text: pageAudio.cc.mediaArtist !== "" ? pageAudio.cc.mediaArtist : I18n.t("Выберите трек в плеере", "Select a track in your player")
                                                color: Theme.fgMuted
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((11) * FontConfig.scale)
                                                elide: Text.ElideRight
                                            }

                                            Row {
                                                spacing: 8
                                                topPadding: 4

                                                Rectangle {
                                                    width: 32; height: 32; radius: 16
                                                    color: npPrevM.containsMouse ? Theme.chipFillHover : Theme.bg
                                                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                                    Text { anchors.centerIn: parent; text: "󰒮"; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                                    MouseArea { id: npPrevM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (pageAudio.cc.player && pageAudio.cc.player.canGoPrevious !== false) pageAudio.cc.player.previous() } }
                                                }

                                                Rectangle {
                                                    width: 36; height: 36; radius: 18
                                                    color: Theme.accentButton(npPlayM.containsMouse)
                                                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                                    Text { anchors.centerIn: parent; text: pageAudio.cc.mediaPlaying ? "󰏤" : "󰐊"; color: Theme.accentInk; font.family: FontConfig.family; font.pixelSize: Math.round((16) * FontConfig.scale)}
                                                    MouseArea { id: npPlayM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (pageAudio.cc.player) pageAudio.cc.player.togglePlaying() } }
                                                }

                                                Rectangle {
                                                    width: 32; height: 32; radius: 16
                                                    color: npNextM.containsMouse ? Theme.chipFillHover : Theme.bg
                                                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                                    Text { anchors.centerIn: parent; text: "󰒭"; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                                    MouseArea { id: npNextM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (pageAudio.cc.player && pageAudio.cc.player.canGoNext !== false) pageAudio.cc.player.next() } }
                                                }

                                                Rectangle {
                                                    id: playerButton
                                                    function activate() { pageAudio.cc.openAndClose(pageAudio.cc.playerPopup) }
                                                    readonly property bool focusedByKey: pageAudio.gridNavigation.focused && pageAudio.cc.contentFocusIndex === 0
                                                    height: 30
                                                    width: openPlayerLabel.implicitWidth + 18
                                                    radius: 15
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: npOpenM.containsMouse ? Theme.chipFillHover : "transparent"
                                                    border.color: focusedByKey ? Theme.accent : Theme.chipFillHover
                                                    border.width: 1
                                                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                                    Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                                    Text {
                                                        id: openPlayerLabel
                                                        anchors.centerIn: parent
                                                        text: I18n.t("󰐾  Плеер", "󰐾  Player")
                                                        color: Theme.fgMuted
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((11) * FontConfig.scale)}

                                                    MouseArea { id: npOpenM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: playerButton.activate() }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    id: outputCard
                                    function activate() { if (pageAudio.cc.sinkAudio) pageAudio.cc.sinkAudio.muted = !pageAudio.cc.sinkAudio.muted }
                                    readonly property bool focusedByKey: pageAudio.gridNavigation.focused && pageAudio.cc.contentFocusIndex === 1
                                    border.color: focusedByKey ? Theme.accent : "transparent"
                                    border.width: focusedByKey ? 2 : 0
                                    width: parent.width; radius: 12; color: Theme.chipFill
                                    implicitHeight: outCol.implicitHeight + 20
                                    Column {
                                        id: outCol
                                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                                        Row {
                                            width: parent.width; spacing: 8
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: pageAudio.cc && pageAudio.cc.sinkAudio && pageAudio.cc.sinkAudio.muted ? "󰝟" : "󰕾"
                                                color: pageAudio.cc && pageAudio.cc.sinkAudio && pageAudio.cc.sinkAudio.muted ? Theme.red : Theme.accent
                                                font.family: FontConfig.family; font.pixelSize: Math.round((16) * FontConfig.scale)
                                                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: outputCard.activate() }
                                            }
                                            Column {
                                                width: parent.width - 70; spacing: 2
                                                Text { width: parent.width; text: pageAudio.cc.nodeName(pageAudio.cc.sink); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale); elide: Text.ElideRight }
                                                Text { text: I18n.t("Вывод", "Output"); color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                            }
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: (pageAudio.cc && pageAudio.cc.sinkAudio) ? Math.round(pageAudio.cc.sinkAudio.volume * 100) + "%" : "--"; color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)}
                                        }
                                        Item {
                                            width: parent.width; height: 18
                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: Theme.bg
                                                Rectangle { width: parent.width * Math.max(0, Math.min(1, (pageAudio.cc && pageAudio.cc.sinkAudio ? pageAudio.cc.sinkAudio.volume : 0))); height: parent.height; radius: 3; color: pageAudio.cc && pageAudio.cc.sinkAudio && pageAudio.cc.sinkAudio.muted ? Theme.fgMuted : Theme.accent; Behavior on width { NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutQuad } } }
                                            }
                                            MouseArea {
                                                anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                                onPressed: (mouse) => { if (pageAudio.cc && pageAudio.cc.sinkAudio) pageAudio.cc.sinkAudio.volume = Math.max(0, Math.min(1, mouse.x / width)) }
                                                onPositionChanged: (mouse) => { if (pressed && pageAudio.cc && pageAudio.cc.sinkAudio) pageAudio.cc.sinkAudio.volume = Math.max(0, Math.min(1, mouse.x / width)) }
                                                onWheel: (wheel) => { if (!(pageAudio.cc && pageAudio.cc.sinkAudio)) return; var step = 0.05; if (pageAudio.cc && pageAudio.cc.sinkAudio) pageAudio.cc.sinkAudio.volume = Math.max(0, Math.min(1, pageAudio.cc.sinkAudio.volume + (wheel.angleDelta.y > 0 ? step : -step))) }
                                            }
                                        }
                                        Column {
                                            width: parent.width; spacing: 4; visible: pageAudio.cc.headphoneBatteries.length > 0
                                            Repeater {
                                                model: pageAudio.cc.headphoneBatteries
                                                delegate: Row {
                                                    id: batteryRow
                                                    required property var modelData
                                                    width: outCol.width; spacing: 8
                                                    Text { text: pageAudio.cc.batteryIcon(batteryRow.modelData.percent); color: pageAudio.cc.batteryColor(batteryRow.modelData.percent); font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                                    Text { width: parent.width - 90; text: batteryRow.modelData.name; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); elide: Text.ElideRight }
                                                    Text { text: batteryRow.modelData.percent + "%"; color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)}
                                                }
                                            }
                                        }
                                        Item {
                                            width: parent.width
                                            visible: pageAudio.cc.outputNodes().length > 0
                                            readonly property int rows: Math.ceil(outNodesRep.count / outTiles.cols)
                                            height: rows * 68 + Math.max(0, rows - 1) * 10
                                            GridLayout {
                                                id: outTiles
                                                anchors.top: parent.top
                                                width: parent.width
                                                readonly property int tileW: 112
                                                readonly property int tileH: 68
                                                readonly property int gap: 10
                                                readonly property int cols: Math.max(1, Math.min(outNodesRep.count, Math.floor((width + gap) / (tileW + gap))))
                                                columns: cols
                                                columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                                                rowSpacing: gap
                                                Repeater {
                                                    id: outNodesRep
                                                    readonly property int columns: outTiles.cols
                                                    model: pageAudio.cc.outputNodes()
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        required property int index
                                                        id: sinkTile
                                                        function activate() { pageAudio.cc.setDefaultSink(modelData) }
                                                        readonly property bool focusedByKey: pageAudio.gridNavigation.isFocused(outNodesRep, index)
                                                        width: 112; height: 68; radius: 14
                                                        color: ((pageAudio.cc.sink && pageAudio.cc.sink === modelData) || devMouse.containsMouse) ? Theme.emphasis(pageAudio.cc.sink && pageAudio.cc.sink === modelData, false, devMouse.containsMouse) : Theme.bg
                                                        border.color: focusedByKey ? Theme.accent2 : (pageAudio.cc.sink && pageAudio.cc.sink === modelData) ? Theme.accent : Theme.chipFillHover; border.width: focusedByKey ? 2 : 1
                                                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                                        Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }
                                                        Column {
                                                            anchors.centerIn: parent
                                                            spacing: 6
                                                            Text {
                                                                anchors.horizontalCenter: parent.horizontalCenter
                                                                text: (pageAudio.cc.sink && pageAudio.cc.sink === sinkTile.modelData) ? "󰄬" : "󰓃"
                                                                color: ((pageAudio.cc.sink && pageAudio.cc.sink === sinkTile.modelData) || devMouse.containsMouse) ? Theme.accentInk : Theme.fgMuted
                                                                font.family: FontConfig.family; font.pixelSize: Math.round((20) * FontConfig.scale)}
                                                            Text {
                                                                anchors.horizontalCenter: parent.horizontalCenter
                                                                width: 96; horizontalAlignment: Text.AlignHCenter
                                                                text: pageAudio.cc.nodeName(sinkTile.modelData)
                                                                color: ((pageAudio.cc.sink && pageAudio.cc.sink === sinkTile.modelData) || devMouse.containsMouse) ? Theme.accentInk : Theme.fg
                                                                font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); elide: Text.ElideRight
                                                            }
                                                        }
                                                        MouseArea { id: devMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sinkTile.activate() }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    id: inputCard
                                    function activate() { Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_SOURCE@", "toggle"]) }
                                    readonly property bool focusedByKey: pageAudio.gridNavigation.focused && pageAudio.cc.contentFocusIndex === 2 + outNodesRep.count
                                    border.color: focusedByKey ? Theme.accent : "transparent"
                                    border.width: focusedByKey ? 2 : 0
                                    width: parent.width; radius: 12; color: Theme.chipFill
                                    implicitHeight: inCol.implicitHeight + 20
                                    Column {
                                        id: inCol
                                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                                        Row {
                                            width: parent.width; spacing: 8
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: pageAudio.cc && pageAudio.cc.sourceAudio && pageAudio.cc.sourceAudio.muted ? "󰍭" : "󰍬"
                                                color: pageAudio.cc && pageAudio.cc.sourceAudio && pageAudio.cc.sourceAudio.muted ? Theme.red : Theme.accent
                                                font.family: FontConfig.family; font.pixelSize: Math.round((16) * FontConfig.scale)
                                                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: inputCard.activate() }
                                            }
                                            Column {
                                                width: parent.width - 70; spacing: 2
                                                Text { width: parent.width; text: pageAudio.cc.nodeName(pageAudio.cc.source); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale); elide: Text.ElideRight }
                                                Text { text: I18n.t("Микрофон", "Microphone"); color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                            }
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: (pageAudio.cc && pageAudio.cc.sourceAudio) ? Math.round(pageAudio.cc.sourceAudio.volume * 100) + "%" : "--"; color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)}
                                        }
                                        Item {
                                            width: parent.width; height: 18
                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: Theme.bg
                                                Rectangle { width: parent.width * Math.max(0, Math.min(1, (pageAudio.cc && pageAudio.cc.sourceAudio ? pageAudio.cc.sourceAudio.volume : 0))); height: parent.height; radius: 3; color: pageAudio.cc && pageAudio.cc.sourceAudio && pageAudio.cc.sourceAudio.muted ? Theme.fgMuted : Theme.green; Behavior on width { NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutQuad } } }
                                            }
                                            MouseArea {
                                                anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                                onPressed: (mouse) => { if (pageAudio.cc && pageAudio.cc.sourceAudio) pageAudio.cc.sourceAudio.volume = Math.max(0, Math.min(1, mouse.x / width)) }
                                                onPositionChanged: (mouse) => { if (pressed && pageAudio.cc && pageAudio.cc.sourceAudio) pageAudio.cc.sourceAudio.volume = Math.max(0, Math.min(1, mouse.x / width)) }
                                                onWheel: (wheel) => { if (!(pageAudio.cc && pageAudio.cc.sourceAudio)) return; var step = 0.05; if (pageAudio.cc && pageAudio.cc.sourceAudio) pageAudio.cc.sourceAudio.volume = Math.max(0, Math.min(1, pageAudio.cc.sourceAudio.volume + (wheel.angleDelta.y > 0 ? step : -step))) }
                                            }
                                        }
                                        Item {
                                            width: parent.width
                                            visible: pageAudio.cc.inputNodes().length > 0
                                            readonly property int rows: Math.ceil(inNodesRep.count / inTiles.cols)
                                            height: rows * 68 + Math.max(0, rows - 1) * 10
                                            GridLayout {
                                                id: inTiles
                                                anchors.top: parent.top
                                                width: parent.width
                                                readonly property int tileW: 112
                                                readonly property int tileH: 68
                                                readonly property int gap: 10
                                                readonly property int cols: Math.max(1, Math.min(inNodesRep.count, Math.floor((width + gap) / (tileW + gap))))
                                                columns: cols
                                                columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                                                rowSpacing: gap
                                                Repeater {
                                                    id: inNodesRep
                                                    readonly property int columns: inTiles.cols
                                                    model: pageAudio.cc.inputNodes()
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        required property int index
                                                        id: sourceTile
                                                        function activate() { pageAudio.cc.setDefaultSource(modelData) }
                                                        readonly property bool focusedByKey: pageAudio.gridNavigation.isFocused(inNodesRep, index)
                                                        width: 112; height: 68; radius: 14
                                                        color: ((pageAudio.cc.source && pageAudio.cc.source === modelData) || inDevMouse.containsMouse) ? Theme.emphasis(pageAudio.cc.source && pageAudio.cc.source === modelData, false, inDevMouse.containsMouse) : Theme.bg
                                                        border.color: focusedByKey ? Theme.accent2 : (pageAudio.cc.source && pageAudio.cc.source === modelData) ? Theme.accent : Theme.chipFillHover; border.width: focusedByKey ? 2 : 1
                                                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                                        Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }
                                                        Column {
                                                            anchors.centerIn: parent
                                                            spacing: 6
                                                            Text {
                                                                anchors.horizontalCenter: parent.horizontalCenter
                                                                text: (pageAudio.cc.source && pageAudio.cc.source === sourceTile.modelData) ? "󰄬" : "󰍬"
                                                                color: ((pageAudio.cc.source && pageAudio.cc.source === sourceTile.modelData) || inDevMouse.containsMouse) ? Theme.accentInk : Theme.fgMuted
                                                                font.family: FontConfig.family; font.pixelSize: Math.round((20) * FontConfig.scale)}
                                                            Text {
                                                                anchors.horizontalCenter: parent.horizontalCenter
                                                                width: 96; horizontalAlignment: Text.AlignHCenter
                                                                text: pageAudio.cc.nodeName(sourceTile.modelData)
                                                                color: ((pageAudio.cc.source && pageAudio.cc.source === sourceTile.modelData) || inDevMouse.containsMouse) ? Theme.accentInk : Theme.fg
                                                                font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); elide: Text.ElideRight
                                                            }
                                                        }
                                                        MouseArea { id: inDevMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sourceTile.activate() }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width; radius: 12; color: Theme.chipFill
                                    implicitHeight: appMixCol.implicitHeight + 20

                                    Column {
                                        id: appMixCol
                                        anchors.fill: parent; anchors.margins: 10; spacing: 8

                                        Text { text: I18n.t("Приложения", "Applications"); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale); font.bold: true }

                                        StatusMessage {
                                            width: parent.width
                                            visible: pageAudio.cc.streamNodes().length === 0
                                            compact: true
                                            centered: false
                                            title: I18n.t("Нет активных потоков", "No active streams")
                                        }

                                        Repeater {
                                            model: pageAudio.cc.streamNodes()

                                            delegate: Column {
                                                id: streamRow
                                                required property var modelData
                                                width: appMixCol.width
                                                spacing: 4

                                                Row {
                                                    width: parent.width
                                                    spacing: 8

                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: (streamRow.modelData.audio && streamRow.modelData.audio.muted) ? "󰝟" : "󰎈"
                                                        color: (streamRow.modelData.audio && streamRow.modelData.audio.muted) ? Theme.red : Theme.accent
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((14) * FontConfig.scale)
                                                        MouseArea {
                                                            anchors.fill: parent; anchors.margins: -6
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: { if (streamRow.modelData.audio) streamRow.modelData.audio.muted = !streamRow.modelData.audio.muted }
                                                        }
                                                    }

                                                    Text {
                                                        width: parent.width - 70
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: pageAudio.cc.streamLabel(streamRow.modelData)
                                                        color: Theme.fg
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((11) * FontConfig.scale)
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 40
                                                        horizontalAlignment: Text.AlignRight
                                                        text: streamRow.modelData.audio ? Math.round(streamRow.modelData.audio.volume * 100) + "%" : "--"
                                                        color: Theme.fgMuted
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((11) * FontConfig.scale)}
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
                                                            width: parent.width * Math.max(0, Math.min(1.5, streamRow.modelData.audio ? streamRow.modelData.audio.volume : 0))
                                                            height: parent.height; radius: 3
                                                            color: (streamRow.modelData.audio && streamRow.modelData.audio.muted) ? Theme.fgMuted : Theme.accent2
                                                            Behavior on width { NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutQuad } }
                                                        }
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent; anchors.margins: -4
                                                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onPressed: (mouse) => { if (streamRow.modelData.audio) streamRow.modelData.audio.volume = Math.max(0, Math.min(1.5, mouse.x / width)) }
                                                        onPositionChanged: (mouse) => { if (pressed && streamRow.modelData.audio) streamRow.modelData.audio.volume = Math.max(0, Math.min(1.5, mouse.x / width)) }
                                                        onWheel: (wheel) => {
                                                            if (!streamRow.modelData.audio) return
                                                            var step = 0.05
                                                            streamRow.modelData.audio.volume = Math.max(0, Math.min(1.5, streamRow.modelData.audio.volume + (wheel.angleDelta.y > 0 ? step : -step)))
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    id: audioButton
                                    function activate() { pageAudio.cc.openAndClose(pageAudio.cc.audioPopup) }
                                    readonly property bool focusedByKey: pageAudio.gridNavigation.focused && pageAudio.cc.contentFocusIndex === pageAudio.gridNavigation.count - 1
                                    width: parent.width; height: 36; radius: 10
                                    color: openAudioMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                    border.color: focusedByKey ? Theme.accent : Theme.chipFillHover
                                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                    Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }
                                    Text { anchors.centerIn: parent; text: I18n.t("Открыть аудио-попап", "Open audio panel"); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)}
                                    MouseArea { id: openAudioMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: audioButton.activate() }
                                }
                            }
                        }
