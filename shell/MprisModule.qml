pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

Item {
    id: root
    readonly property var hostPanel: root.QsWindow.window
    implicitWidth: contentRow.implicitWidth + 8
    implicitHeight: 40

    // Keep metadata and geometry up to date even outside the viewport.
    // Only the shared position timer and this view's animations can sleep.
    property bool monitoring: visible
    property Flickable viewport: null
    readonly property bool subscribed: monitoring && visible && BarMediaService.inViewport(root, viewport)
    readonly property bool motion: subscribed && Theme.motionEnabled
    Component.onCompleted: BarMediaService.attach(root)
    Component.onDestruction: BarMediaService.detach(root)

    property var popup: null
    property var player: BarMediaService.player
    readonly property string trackText: BarMediaService.trackText
    readonly property string artistText: BarMediaService.artistText
    readonly property string albumText: BarMediaService.albumText
    readonly property string albumArt: BarMediaService.albumArt
    readonly property real position: BarMediaService.position
    readonly property real length: BarMediaService.length
    readonly property real progress: (length > 0 && position >= 0) ? Math.max(0, Math.min(1, position / length)) : 0
    readonly property bool playing: player ? player.isPlaying : false
    readonly property bool hasTrack: trackText !== "" || artistText !== ""

    function formatTime(sec) {
        if (sec === undefined || sec === null || isNaN(sec) || sec < 0) sec = 0
        var total = Math.floor(sec)
        var h = Math.floor(total / 3600)
        var m = Math.floor((total % 3600) / 60)
        var s = total % 60
        if (h > 0) return h + ":" + (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
        return m + ":" + (s < 10 ? "0" : "") + s
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 8

        Rectangle {
            id: coverThumb
            anchors.verticalCenter: parent.verticalCenter
            width: 28
            height: 28
            radius: 8
            color: Theme.chipFill
            clip: true
            border.color: (coverArea.containsMouse && root.player) ? Theme.accent : Theme.chipFillHover
            border.width: 1
            Behavior on border.color { enabled: root.motion; ColorAnimation { duration: Theme.motionFeedback } }

            Image {
                anchors.fill: parent
                source: root.albumArt
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: root.albumArt !== ""
            }

            Text {
                anchors.centerIn: parent
                text: root.playing ? "󰎈" : "󰎆"
                color: root.playing ? Theme.accent : Theme.fgMuted
                font.family: FontConfig.family
                font.pixelSize: Math.round((14) * FontConfig.scale)
                visible: root.albumArt === ""
            }

            MouseArea {
                id: coverArea
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.popup.toggleFromBar(root.hostPanel?.screen)
            }
        }

        Item {
            id: textWrap
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: textCol.implicitWidth
            implicitHeight: textCol.implicitHeight
            width: implicitWidth
            height: implicitHeight
            clip: true

            Column {
                id: textCol
                spacing: 1
                width: Math.max(titleText.implicitWidth, metaRow.visible ? metaRow.implicitWidth : 0, 1)

                Text {
                    id: titleText
                    width: Math.min(implicitWidth, Math.round(80 * FontConfig.scale))
                    text: root.trackText !== "" ? root.trackText : (root.player ? (root.player.identity || I18n.t("Медиа", "Media")) : I18n.t("Нет трека", "No track"))
                    color: root.hasTrack ? (trackArea.containsMouse ? Theme.accent : Theme.fg) : Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((13) * FontConfig.scale)
                    font.bold: root.hasTrack
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    Behavior on color { enabled: root.motion; ColorAnimation { duration: Theme.motionFeedback } }
                }

                Row {
                    id: metaRow
                    spacing: 5
                    visible: root.artistText !== "" || (root.length > 0 && root.hasTrack)

                    Text {
                        width: visible ? Math.min(implicitWidth, Math.round(72 * FontConfig.scale)) : 0
                        text: root.artistText
                        visible: root.artistText !== ""
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((10) * FontConfig.scale)
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Text {
                        visible: root.artistText !== "" && root.length > 0
                        text: "·"
                        color: Theme.overlay
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((10) * FontConfig.scale)}

                    Text {
                        visible: root.length > 0
                        text: root.formatTime(root.position) + " / " + root.formatTime(root.length)
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((10) * FontConfig.scale)}
                }
            }

            MouseArea {
                id: trackArea
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.popup.toggleFromBar(root.hostPanel?.screen)
                onWheel: (wheel) => {
                    if (!root.player) return
                    if (wheel.angleDelta.y > 0) { if (root.player.canGoNext !== false) root.player.next() }
                    else { if (root.player.canGoPrevious !== false) root.player.previous() }
                }
            }
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 24; height: 24; radius: 12
            color: playArea.containsMouse ? Theme.chipFillHover : "transparent"
            opacity: root.player ? 1 : 0.35
            Behavior on color { enabled: root.motion; ColorAnimation { duration: Theme.motionFeedback } }
            Text {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: root.playing ? 0 : 1
                text: root.playing ? "󰏤" : "󰐊"
                color: playArea.containsMouse ? Theme.accent : Theme.fg
                font.family: FontConfig.family
                font.pixelSize: Math.round((14) * FontConfig.scale)
                Behavior on color { enabled: root.motion; ColorAnimation { duration: Theme.motionFeedback } }
            }
            MouseArea {
                id: playArea
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                enabled: root.player !== null
                onClicked: { if (root.player) root.player.togglePlaying() }
            }
        }

    }

    Rectangle {
        id: barProgress
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 1
        height: 3
        radius: 1.5
        color: Theme.chipFill
        visible: root.length > 0

        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width * root.progress
            height: parent.height
            radius: 1.5
            color: root.playing ? Theme.accent : Theme.overlay
            Behavior on width { enabled: root.motion; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutQuad } }
            Behavior on color { enabled: root.motion; ColorAnimation { duration: Theme.motionEnter } }
        }
    }
}
