pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Io
import "menuparts" as PopupParts
import "player-selection.js" as PlayerSelection

BarPopupWindow {
    id: root
    WlrLayershell.namespace: "quickshell-playerpopup"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? playerCard : null; radius: playerCard.radius }
    }

    property var player: null
    property var playersList: []
    property string pinnedId: ""

    property string trackText: ""
    property string artistText: ""
    property string albumText: ""
    property string albumArt: ""
    property real position: 0
    property real length: 0
    property real volume: 0
    property bool shuffle: false
    property int loopState: 0
    property bool dragging: false
    property real dragPos: 0

    readonly property real shownPos: dragging ? dragPos : position
    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, shownPos / length)) : 0
    readonly property string playerName: player ? (player.identity || I18n.t("Плеер", "Player")) : ""
    readonly property bool canSeekNow: player !== null && length > 0 && player.canSeek !== false
    readonly property string loopLabel: loopState === 1 ? I18n.t("Трек", "Track") : (loopState === 2 ? I18n.t("Плейлист", "Playlist") : I18n.t("Выкл", "Off"))

    function isFreshPlayer(candidate) {
        if (!candidate || candidate.playbackState === MprisPlaybackState.Stopped) return false
        return ((candidate.trackTitle && candidate.trackTitle !== "") ||
                (candidate.trackArtist && candidate.trackArtist !== ""))
    }

    IpcHandler {
        target: "playerpopup"
        function toggle(): void { root.togglePanel() }
    }

    function formatTime(sec) {
        if (sec === undefined || sec === null || isNaN(sec) || sec < 0) sec = 0
        var total = Math.floor(sec)
        var h = Math.floor(total / 3600)
        var m = Math.floor((total % 3600) / 60)
        var s = total % 60
        if (h > 0) return h + ":" + (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
        return m + ":" + (s < 10 ? "0" : "") + s
    }

    function selectPlayer(identity) {
        root.pinnedId = identity
        retryTimer1.restart()
    }

    function seekTo(ratio) {
        if (!canSeekNow) return
        seekToPosition(ratio * length)
    }

    function seekBy(seconds) {
        if (!canSeekNow) return
        seekToPosition((player.position || position || 0) + seconds)
    }

    function seekToPosition(target) {
        if (!root.player || !canSeekNow) return
        target = Math.max(0, Math.min(length, target))
        var cur = root.player.position || 0
        try {
            if (typeof root.player.seek === "function") root.player.seek(target - cur)
            else root.player.position = target
        } catch (e) {
            try { root.player.position = target } catch (e2) {}
        }
        root.position = target
    }

    function cycleLoop() {
        if (!root.player || root.player.loopSupported === false) return
        if (root.loopState === 0) root.player.loopState = 1
        else if (root.loopState === 1) root.player.loopState = 2
        else root.player.loopState = 0
    }

    function updatePlayer() {
        var players = Mpris.players ? Mpris.players.values : []

        var selection = PlayerSelection.choose(players, root.pinnedId, function(p) { return root.isFreshPlayer(p) })
        var chosen = selection.player
        root.playersList = PlayerSelection.candidates(players, function(p) { return root.isFreshPlayer(p) })
        root.pinnedId = selection.pinnedId
        if (selection.changing === true) switchTimer.restart()

        // A stopped/disappeared player is not a pending track. Metadata
        // changes will select it again; do not keep a stale, actionable card
        // or restart timers forever after the last player closes.
        root.player = chosen
        if (!chosen) {
            root.trackText = ""
            root.artistText = ""
            root.albumText = ""
            root.albumArt = ""
            root.position = 0
            root.length = 0
            root.volume = 0
            root.shuffle = false
            root.loopState = 0
            return
        }

        var title = chosen.trackTitle || ""
        var artist = chosen.trackArtist || ""
        root.trackText = title
        root.artistText = artist
        root.albumText = chosen.trackAlbum || ""
        root.albumArt = chosen.trackArtUrl || ""
        root.length = chosen.length || 0
        root.position = chosen.position || 0
        root.volume = chosen.volume || 0
        root.shuffle = chosen.shuffle === true
        root.loopState = chosen.loopState !== undefined ? chosen.loopState : 0
    }

    Component.onCompleted: updatePlayer()

    onPlayerChanged: dragging = false
    onTrackTextChanged: {
        if (root.visible && Theme.motionEnabled) trackPulse.restart()
        if (root.visible && trackText !== "") retryTimer2.restart()
    }

    onVisibleChanged: {
        if (visible) {
            updatePlayer()
            retryTimer1.restart()
            retryTimer2.restart()
            playerCard.forceActiveFocus()
        } else {
            root.dragging = false
            retryTimer1.stop()
            retryTimer2.stop()
            trackPulse.stop()
            infoCol.opacity = 1
        }
    }

    Connections {
        target: Mpris.players
        function onValuesChanged() { root.updatePlayer() }
    }

    Instantiator {
        model: Mpris.players
        delegate: Connections {
            required property var modelData
            target: modelData
            ignoreUnknownSignals: true
            function onIsPlayingChanged() { root.updatePlayer() }
            function onPlaybackStateChanged() { root.updatePlayer() }
            function onTrackTitleChanged() { root.updatePlayer() }
            function onTrackArtistChanged() { root.updatePlayer() }
        }
    }

    Connections {
        target: root.player
        ignoreUnknownSignals: true
        function onPostTrackChanged() { retryTimer1.restart(); retryTimer2.restart(); root.updatePlayer() }
        function onIsPlayingChanged() { root.updatePlayer() }
        function onTrackArtUrlChanged() { root.updatePlayer() }
        function onTrackTitleChanged() { root.updatePlayer() }
        function onTrackArtistChanged() { root.updatePlayer() }
        function onTrackAlbumChanged() { root.updatePlayer() }
        function onPositionChanged() { if (!root.dragging && root.player) root.position = root.player.position || 0 }
        function onLengthChanged() { root.length = root.player ? (root.player.length || 0) : 0 }
        function onVolumeChanged() { if (root.player && !volumeSlider.pressed) root.volume = root.player.volume || 0 }
        function onShuffleChanged() { if (root.player) root.shuffle = root.player.shuffle }
        function onLoopStateChanged() { if (root.player) root.loopState = root.player.loopState }
    }

    Timer { id: retryTimer1; interval: 350; repeat: false; onTriggered: root.updatePlayer() }
    Timer { id: retryTimer2; interval: 900; repeat: false; onTriggered: root.updatePlayer() }

    Timer {
        id: switchTimer
        interval: 320
        repeat: false
        onTriggered: root.updatePlayer()
    }

    Timer {
        interval: 500
        running: root.visible && root.player !== null && root.player.isPlaying
        repeat: true
        onTriggered: {
            if (root.player && !root.dragging) {
                root.position = root.player.position || 0
                root.length = root.player.length || 0
            }
        }
    }

    CloseHandler { target: root }

    BarPopupSurface {
        id: playerCard
        host: root
        preferredWidth: 660
        preferredHeight: root.player ? Math.max(256 * Theme.popupWidthScale, playerRow.implicitHeight + 2 * Theme.popupInset)
                                     : emptyState.implicitHeight + 3 * Theme.popupInset
        edge: root.player && root.player.isPlaying ? (Theme.mediaAccentActive ? Theme.mediaAccent : Theme.accent) : Theme.glassBorderStrong
        sheen: true
        sheenActive: root.visible
        sheenOpacity: 0.7


        focus: true
        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Escape) { root.dismiss(); event.accepted = true; return }
            if (!root.player) return

            if (event.key === Qt.Key_Space || event.key === Qt.Key_K) {
                if (root.player.canTogglePlaying !== false) root.player.togglePlaying()
                event.accepted = true
            } else if (event.key === Qt.Key_Right && (event.modifiers & Qt.ShiftModifier)) {
                if (root.player.canGoNext !== false) root.player.next(); event.accepted = true
            } else if (event.key === Qt.Key_Left && (event.modifiers & Qt.ShiftModifier)) {
                if (root.player.canGoPrevious !== false) root.player.previous(); event.accepted = true
            } else if (event.key === Qt.Key_Right) {
                root.seekBy(5); event.accepted = true
            } else if (event.key === Qt.Key_Left) {
                root.seekBy(-5); event.accepted = true
            } else if (event.key === Qt.Key_Up) {
                if (root.player.volumeSupported !== false) { root.volume = Math.min(1, root.volume + 0.05); root.player.volume = root.volume }
                event.accepted = true
            } else if (event.key === Qt.Key_Down) {
                if (root.player.volumeSupported !== false) { root.volume = Math.max(0, root.volume - 0.05); root.player.volume = root.volume }
                event.accepted = true
            } else if (event.key === Qt.Key_L) {
                root.cycleLoop(); event.accepted = true
            } else if (event.key === Qt.Key_S) {
                if (root.player.shuffleSupported !== false) { root.player.shuffle = !root.player.shuffle; root.shuffle = root.player.shuffle }
                event.accepted = true
            }
        }

        MouseArea { anchors.fill: parent; onClicked: {} }

        Flickable {
            id: mediaViewport
            anchors.fill: parent
            anchors.margins: Theme.popupInset
            contentWidth: width
            contentHeight: playerRow.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            visible: root.player !== null

            RowLayout {
                id: playerRow
                width: mediaViewport.width
                height: Math.max(implicitHeight, mediaViewport.height)
                spacing: Theme.popupInset

                Rectangle {
                    id: coverBox
                    visible: playerCard.width >= 560 * Theme.popupWidthScale
                    Layout.preferredWidth: 196
                    Layout.preferredHeight: 196
                    Layout.alignment: Qt.AlignVCenter
                    radius: 18
                    color: Theme.chipFill
                    clip: true
                    border.color: root.albumArt !== "" ? Theme.chipFillHover : "transparent"
                    border.width: 1

                    Rectangle {
                        anchors.fill: parent
                        visible: coverArt.status !== Image.Ready
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28) }
                            GradientStop { position: 0.55; color: Qt.rgba(Theme.accent2.r, Theme.accent2.g, Theme.accent2.b, 0.12) }
                            GradientStop { position: 1.0; color: Theme.chipFill }
                        }
                    }

                    Image {
                        id: coverArt
                        anchors.fill: parent
                        source: root.albumArt
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: coverArt.status === Image.Ready
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 56
                        visible: coverArt.status === Image.Ready
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 1.0; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.45) }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: root.player && root.player.isPlaying ? "󰝚" : "󰎈"
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((58) * FontConfig.scale)
                        visible: coverArt.status !== Image.Ready
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.margins: 10
                        height: 24
                        width: artStatusRow.implicitWidth + 14
                        radius: 12
                        color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.72)
                        border.color: Theme.chipFillHover
                        border.width: 1
                        visible: root.player !== null

                        Row {
                            id: artStatusRow
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.player && root.player.isPlaying ? "󰐊" : "󰏤"
                                color: root.player && root.player.isPlaying ? Theme.green : Theme.fg
                                font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)}
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.formatTime(root.shownPos)
                                color: Theme.fg
                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                        }
                    }
                }

                ColumnLayout {
                    id: infoCol
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.fillHeight: true
                    spacing: 8

                    GridLayout {
                        id: topRow
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        readonly property bool compact: width < 255 * FontConfig.scale
                        columns: compact ? 1 : 3
                        columnSpacing: 8
                        rowSpacing: 4

                        ListView {
                            id: chipsRow
                            visible: root.playersList.length > 1
                            Layout.row: 0
                            Layout.column: 0
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.preferredWidth: Math.min(contentWidth, topRow.width)
                            Layout.preferredHeight: 24
                            implicitHeight: 24
                            orientation: ListView.Horizontal
                            spacing: 6
                            clip: true
                            interactive: contentWidth > width
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.playersList

                            delegate: Rectangle {
                                id: playerChip
                                required property var modelData
                                width: Math.min(105, chipText.implicitWidth + 18)
                                height: 24
                                radius: 12
                                color: root.player === playerChip.modelData ? Theme.emphasis(true, false, false) : Theme.chipFill
                                border.color: root.player === playerChip.modelData ? Theme.accent : Theme.chipFillHover
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                Text {
                                    id: chipText
                                    anchors.centerIn: parent
                                    width: Math.min(implicitWidth, parent.width - 12)
                                    text: playerChip.modelData.identity || "player"
                                    color: root.player === playerChip.modelData ? Theme.accentInk : Theme.fgMuted
                                    font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                                    font.bold: root.player === playerChip.modelData
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignHCenter
                                }
                                PopupParts.BarPopupAction { label: chipText.text; onTriggered: root.selectPlayer(playerChip.modelData.identity || "") }
                            }
                        }

                        Rectangle {
                            visible: root.playersList.length <= 1
                            implicitHeight: 24
                            Layout.preferredWidth: Math.min(idBadge.implicitWidth + 16, topRow.compact ? topRow.width : 150)
                            Layout.row: 0
                            Layout.column: 0
                            Layout.minimumWidth: 0
                            Layout.maximumWidth: topRow.compact ? topRow.width : 150
                            radius: 12
                            clip: true
                            color: Theme.chipFill
                            border.color: Theme.chipFillHover
                            border.width: 1
                            Text {
                                id: idBadge
                                anchors.centerIn: parent
                                width: Math.min(idBadge.implicitWidth, parent.width - 16)
                                text: root.playerName !== "" ? root.playerName : "MPRIS"
                                color: Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                                elide: Text.ElideRight
                            }
                        }

                        Item {
                            visible: !topRow.compact
                            Layout.row: 0
                            Layout.column: 1
                            Layout.fillWidth: true
                        }

                        RowLayout {
                            id: volumeGroup
                            Layout.row: topRow.compact ? 1 : 0
                            Layout.column: topRow.compact ? 0 : 2
                            Layout.alignment: topRow.compact ? Qt.AlignLeft : Qt.AlignRight
                            Layout.fillWidth: topRow.compact
                            Layout.preferredWidth: topRow.compact ? topRow.width : volumeIcon.implicitWidth + 2 * spacing + 86 + Math.max(34, percentText.implicitWidth)
                            Layout.minimumWidth: 0
                            spacing: 6
                            visible: root.player !== null && root.player.volumeSupported !== false
                            Text {
                                id: volumeIcon
                                text: root.volume <= 0.001 ? "󰝟" : (root.volume < 0.5 ? "󰖀" : "󰕾")
                                color: Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale)
                                MouseArea {
                                    anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                    onClicked: { if (root.player) { root.volume = root.volume > 0 ? 0 : 0.5; root.player.volume = root.volume } }
                                }
                            }
                            Item {
                                id: volumeSlider
                                property bool pressed: false
                                Layout.fillWidth: true
                                Layout.minimumWidth: 16
                                Layout.preferredWidth: 86
                                implicitHeight: topRow.compact ? 24 : 22
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width; height: 6; radius: 3; color: Theme.chipFill
                                    Rectangle {
                                        width: parent.width * Math.max(0, Math.min(1, root.volume))
                                        height: parent.height; radius: 3; color: Theme.teal
                                        Behavior on width { NumberAnimation { duration: Theme.motionFeedback } }
                                    }
                                }
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Math.max(0, Math.min(parent.width - width, parent.width * root.volume - width / 2))
                                    width: 10; height: 10; radius: 5; color: Theme.teal
                                    visible: volumeArea.containsMouse || volumeSlider.pressed
                                }
                                MouseArea {
                                    id: volumeArea
                                    preventStealing: true
                                    anchors.fill: parent; anchors.topMargin: -4; anchors.bottomMargin: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onPressed: (mouse) => { volumeSlider.pressed = true; root.volume = Math.max(0, Math.min(1, mouse.x / volumeSlider.width)); if (root.player) root.player.volume = root.volume }
                                    onPositionChanged: (mouse) => { if (pressed) { root.volume = Math.max(0, Math.min(1, mouse.x / volumeSlider.width)); if (root.player) root.player.volume = root.volume } }
                                    onCanceled: volumeSlider.pressed = false
                                    onReleased: volumeSlider.pressed = false
                                    onWheel: (wheel) => { if (!root.player) return; root.volume = Math.max(0, Math.min(1, root.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))); root.player.volume = root.volume }
                                }
                            }
                            Text {
                                id: percentText
                                Layout.minimumWidth: Math.max(34, implicitWidth)
                                horizontalAlignment: Text.AlignRight
                                text: Math.round(root.volume * 100) + "%"
                                color: Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: root.trackText !== "" ? root.trackText : I18n.t("Неизвестный трек", "Unknown track")
                            color: Theme.fg
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((20) * FontConfig.scale)
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: root.artistText !== "" ? root.artistText : I18n.t("Неизвестный исполнитель", "Unknown artist")
                            color: Theme.fgMuted
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((13) * FontConfig.scale)
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: root.albumText !== ""
                            textFormat: Text.PlainText
                            text: "󰀥  " + root.albumText
                            color: Theme.fgMuted
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((12) * FontConfig.scale)
                            elide: Text.ElideRight
                            opacity: 0.9
                        }
                    }

                    SequentialAnimation {
                        id: trackPulse
                        running: false
                        NumberAnimation { target: infoCol; property: "opacity"; from: 0.35; to: 1.0; duration: Theme.motionLayout; easing.type: Easing.OutQuad }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 4

                        Item {
                            id: seekBar
                            Layout.fillWidth: true
                            implicitHeight: 20
                            opacity: root.length > 0 ? 1 : 0.4

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: seekArea.containsMouse || root.dragging ? 8 : 6
                                radius: height / 2
                                color: Theme.chipFill
                                Behavior on height { NumberAnimation { duration: Theme.motionFeedback } }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width * root.progress
                                    height: parent.height
                                    radius: height / 2
                                    color: root.canSeekNow ? Theme.accent : Theme.overlay
                                    Behavior on width { NumberAnimation { duration: root.dragging ? 0 : Theme.motionEnter } }
                                }

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Math.max(0, Math.min(parent.width - width, parent.width * root.progress - width / 2))
                                    width: 12; height: 12; radius: 6
                                    color: Theme.accent2
                                    border.color: Theme.bg
                                    border.width: 2
                                    visible: root.canSeekNow && (seekArea.containsMouse || root.dragging)
                                }
                            }

                            MouseArea {
                                id: seekArea
                                anchors.fill: parent
                                anchors.topMargin: -6
                                anchors.bottomMargin: -6
                                preventStealing: true
                                onCanceled: root.dragging = false
                                hoverEnabled: true
                                enabled: root.canSeekNow
                                cursorShape: root.canSeekNow ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onPressed: (mouse) => { if (!root.canSeekNow) return; root.dragging = true; root.dragPos = Math.max(0, Math.min(root.length, (mouse.x / seekBar.width) * root.length)) }
                                onPositionChanged: (mouse) => { if (pressed && root.canSeekNow) root.dragPos = Math.max(0, Math.min(root.length, (mouse.x / seekBar.width) * root.length)) }
                                onReleased: { if (root.dragging && root.canSeekNow && root.length > 0) root.seekTo(root.dragPos / root.length); root.dragging = false }
                                onWheel: (wheel) => { if (!root.canSeekNow) return; var delta = wheel.angleDelta.y > 0 ? 0.03 : -0.03; root.seekTo(Math.max(0, Math.min(1, root.progress + delta))) }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: root.formatTime(root.shownPos)
                                color: Theme.fg
                                font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)}
                            Item { Layout.fillWidth: true }
                            Text {
                                visible: root.length > 0 && infoCol.width >= 225 * FontConfig.scale
                                text: "-" + root.formatTime(Math.max(0, root.length - root.shownPos)) + "  ·  " + Math.round(root.progress * 100) + "%"
                                color: Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                            Item { Layout.fillWidth: true }
                            Text {
                                text: root.length > 0 ? root.formatTime(root.length) : "--:--"
                                color: Theme.fg
                                font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)}
                        }
                    }

                    RowLayout {
                        id: transport
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        readonly property bool compact: width < 310
                        spacing: compact ? 2 : 10

                        Rectangle {
                            implicitWidth: 34; implicitHeight: 34; radius: 17
                            color: shuffleBtn.containsMouse ? Theme.chipFillHover : "transparent"
                            border.color: root.shuffle ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.5) : "transparent"
                            border.width: 1
                            opacity: (root.player && root.player.shuffleSupported === false) ? 0.35 : 1
                            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                            Text { anchors.centerIn: parent; text: "󰒟"; color: root.shuffle ? Theme.accent : Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((15) * FontConfig.scale)}
                            PopupParts.BarPopupAction {
                                label: I18n.t("Перемешивание", "Shuffle")
                                id: shuffleBtn
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                enabled: root.player && root.player.shuffleSupported !== false
                                onTriggered: { if (!root.player) return; root.player.shuffle = !root.player.shuffle; root.shuffle = root.player.shuffle }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Row {
                            spacing: transport.compact ? 4 : 10
                            Rectangle {
                                width: 40; height: 40; radius: 20
                                anchors.verticalCenter: parent.verticalCenter
                                color: prevBtn.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                opacity: (root.player && root.player.canGoPrevious === false) ? 0.4 : 1
                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                Text { anchors.centerIn: parent; text: "󰒮"; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((20) * FontConfig.scale)}
                                PopupParts.BarPopupAction {
                                    label: I18n.t("Предыдущий трек", "Previous track")
                                    id: prevBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    enabled: root.player && root.player.canGoPrevious !== false
                                    onTriggered: { if (root.player) root.player.previous() }
                                }
                            }

                            Rectangle {
                                width: 52; height: 52; radius: 26
                                color: Theme.accentButton(playBtn.containsMouse)
                                opacity: playBtn.enabled ? 1 : Theme.disabledOpacity
                                scale: playBtn.pressed ? 0.96 : 1
                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                Behavior on scale { NumberAnimation { duration: Theme.motionFeedback } }
                                Text {
                                    anchors.centerIn: parent
                                    anchors.horizontalCenterOffset: (root.player && root.player.isPlaying) ? 0 : 1
                                    text: root.player && root.player.isPlaying ? "󰏤" : "󰐊"
                                    color: Theme.accentInk
                                    font.family: FontConfig.family; font.pixelSize: Math.round((24) * FontConfig.scale)}
                                PopupParts.BarPopupAction {
                                    label: root.player?.isPlaying ? I18n.t("Пауза", "Pause") : I18n.t("Воспроизвести", "Play")
                                    enabled: !!root.player && root.player.canTogglePlaying !== false
                                    id: playBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onTriggered: { if (root.player) root.player.togglePlaying() }
                                }
                            }

                            Rectangle {
                                width: 40; height: 40; radius: 20
                                anchors.verticalCenter: parent.verticalCenter
                                color: nextBtn.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                opacity: (root.player && root.player.canGoNext === false) ? 0.4 : 1
                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                Text { anchors.centerIn: parent; text: "󰒭"; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((20) * FontConfig.scale)}
                                PopupParts.BarPopupAction {
                                    label: I18n.t("Следующий трек", "Next track")
                                    id: nextBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    enabled: root.player && root.player.canGoNext !== false
                                    onTriggered: { if (root.player) root.player.next() }
                                }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            implicitWidth: 34; implicitHeight: 34; radius: 17
                            color: loopBtn.containsMouse ? Theme.chipFillHover : "transparent"
                            border.color: root.loopState !== 0 ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.5) : "transparent"
                            border.width: 1
                            opacity: (root.player && root.player.loopSupported === false) ? 0.35 : 1
                            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                            Text {
                                anchors.centerIn: parent
                                text: root.loopState === 1 ? "󰑘" : (root.loopState === 2 ? "󰑖" : "󰑗")
                                color: root.loopState !== 0 ? Theme.accent : Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((15) * FontConfig.scale)}
                            PopupParts.BarPopupAction {
                                label: I18n.t("Повтор: ", "Repeat: ") + root.loopLabel
                                id: loopBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                enabled: root.player && root.player.loopSupported !== false
                                onTriggered: root.cycleLoop()
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 3
                        Text {
                            visible: root.shuffle || root.loopState !== 0
                            text: (root.shuffle ? I18n.t("󰒟 Перемешивание", "󰒟 Shuffle") : "") + (root.shuffle && root.loopState !== 0 ? "  ·  " : "") + (root.loopState !== 0 ? (I18n.t("󰑖 Повтор: ", "󰑖 Repeat: ") + root.loopLabel) : "")
                            color: Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                        }
                        Text {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: I18n.t("Space — пауза  ·  ←/→ — перемотка  ·  Shift+←/→ — трек  ·  ↑/↓ — громкость", "Space — pause  ·  ←/→ — seek  ·  Shift+←/→ — track  ·  ↑/↓ — volume")
                            color: Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round(10 * FontConfig.scale)
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
        }

        StatusMessage {
            id: emptyState
            anchors.centerIn: parent
            visible: root.player === null
            z: 10
            icon: "󰎆"
            iconSize: 30
            width: Math.max(1, Math.min(360 * Theme.popupWidthScale, parent.width - 2 * Theme.popupInset))
            title: I18n.t("Ничего не играет", "Nothing playing")
            hint: I18n.t("Запустите музыку или видео в любом MPRIS-плеере", "Start playback in an MPRIS player")
        }
    }
}
