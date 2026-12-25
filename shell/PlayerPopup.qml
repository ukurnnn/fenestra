pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Io
import "menuparts" as PopupParts
import "player-selection.js" as PlayerSelection

BarPopupWindow {
    id: root
    interactionItem: playerCard
    interactionRadius: playerCard.effectiveRadius
    WlrLayershell.namespace: "quickshell-playerpopup"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur && !root.nativeBackdropRequested && root.revealProgress > 0 ? playerCard : null; radius: playerCard.radius }
    }

    property var player: null
    property var playersList: []
    property string pinnedId: ""

    property string trackText: ""
    property string artistText: ""
    property string albumText: ""
    property string albumArt: ""
    property real position: -1
    // QS can return position() for length() when MPRIS has no track duration.
    readonly property real length: player && player.lengthSupported !== false
            && Number.isFinite(player.length) && player.length > 0 ? player.length : 0
    readonly property real volume: hasVolume ? Math.max(0, player.volume) : 0
    readonly property bool shuffle: !!player && player.shuffleSupported !== false && player.shuffle === true
    readonly property int loopState: player && player.loopSupported !== false ? (player.loopState || 0) : 0
    property bool shortcutsOpen: false
    property real lastAudibleVolume: 0.5
    property bool dragging: false
    property real dragPos: 0

    readonly property real shownPos: dragging ? dragPos : position
    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, shownPos / length)) : 0
    readonly property string playerName: player ? (player.identity || I18n.t("Плеер", "Player")) : ""
    readonly property bool positionKnown: !!player && player.positionSupported !== false && position >= 0
    readonly property bool canControlPlayer: !!player && player.canControl !== false
    readonly property bool canSeekNow: canControlPlayer && positionKnown && length > 0 && player.canSeek !== false
    readonly property bool hasVolume: !!player && player.volumeSupported !== false && Number.isFinite(player.volume)
    readonly property bool canVolume: canControlPlayer && hasVolume
    readonly property bool canShuffle: canControlPlayer && player.shuffleSupported !== false
    readonly property bool canLoop: canControlPlayer && player.loopSupported !== false
    onCanSeekNowChanged: if (!canSeekNow) dragging = false

    function readPosition() {
        if (!player || player.positionSupported === false) return -1
        const value = player.position
        return Number.isFinite(value) && value >= 0 ? value : -1
    }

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
        if (!identity || identity === root.pinnedId) return
        root.pinnedId = identity
        updatePlayer()
    }

    function seekTo(ratio) {
        if (!canSeekNow) return
        seekToPosition(ratio * length)
    }

    function seekBy(seconds) {
        if (!canSeekNow) return
        const current = readPosition()
        if (current >= 0) seekToPosition(current + seconds)
    }

    function seekToPosition(target) {
        if (!root.player || !canSeekNow) return
        target = Math.max(0, Math.min(length, target))
        const cur = readPosition()
        if (cur < 0) return
        try {
            if (typeof root.player.seek === "function") root.player.seek(target - cur)
            else root.player.position = target
        } catch (e) {
            try { root.player.position = target } catch (e2) {}
        }
        root.position = target
    }

    function setVolume(value) {
        if (!canVolume) return
        const level = Math.max(0, Math.min(1, value))
        player.volume = level
    }

    function toggleMute() {
        if (!canVolume) return
        if (volume > 0) {
            lastAudibleVolume = Math.min(1, volume)
            setVolume(0)
        } else {
            setVolume(lastAudibleVolume)
        }
    }

    function cycleLoop() {
        if (!canLoop) return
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
            root.position = -1
            return
        }

        var title = chosen.trackTitle || ""
        var artist = chosen.trackArtist || ""
        root.trackText = title
        root.artistText = artist
        root.albumText = chosen.trackAlbum || ""
        root.albumArt = chosen.trackArtUrl || ""
        root.position = readPosition()
    }

    Component.onCompleted: updatePlayer()

    onPlayerChanged: {
        dragging = false
        lastAudibleVolume = player && player.volume > 0 ? Math.min(1, player.volume) : 0.5
    }
    onTrackTextChanged: {
        dragging = false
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
            root.shortcutsOpen = false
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
        function onPositionChanged() { if (!root.dragging) root.position = root.readPosition() }
        function onPositionSupportedChanged() { root.position = root.readPosition() }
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
        running: root.visible && root.player !== null && root.player.isPlaying && root.player.positionSupported !== false
        repeat: true
        onTriggered: {
            if (root.player && !root.dragging) {
                root.position = root.readPosition()
            }
        }
    }

    CloseHandler { target: root }

    // Small native vector glyphs keep transport controls recognizable without
    // depending on a particular Nerd Font or downloading an icon pack.
    component Glyph: Item {
        id: glyph
        required property string icon
        property color ink: Theme.fg
        property int extent: 20
        implicitWidth: extent
        implicitHeight: extent
        readonly property string outline: {
            switch (icon) {
            case "sound": return "M3 9H7L12 5V19L7 15H3Z M15 8.5Q19 12 15 15.5 M18 5.5Q25 12 18 18.5"
            case "muted": return "M3 9H7L12 5V19L7 15H3Z M16 9L22 15M22 9L16 15"
            case "pause": return "M8 5V19M16 5V19"
            case "play": return "M7 4.5L19 12L7 19.5Z"
            case "prev": return "M5 5V19M18.5 5.5L8.5 12L18.5 18.5Z"
            case "next": return "M19 5V19M5.5 5.5L15.5 12L5.5 18.5Z"
            case "shuffle": return "M3 6.5H6C10 6.5 14 17.5 18 17.5H21M18 14.5L21 17.5L18 20.5 M3 17.5H6C7.2 17.5 8.4 16.4 10 14.4 M14 9.6C15.6 7.6 16.8 6.5 18 6.5H21 M18 3.5L21 6.5L18 9.5"
            case "repeat1": return "M4 10V9Q4 6 7 6H20L17 3M20 6L17 9 M20 14V15Q20 18 17 18H4L7 21M4 18L7 15 M10.5 10.5L12.5 9.5V14.5"
            case "repeat": return "M4 10V9Q4 6 7 6H20L17 3M20 6L17 9 M20 14V15Q20 18 17 18H4L7 21M4 18L7 15"
            case "close": return "M6 6L18 18M18 6L6 18"
            case "keys": return "M4 5.5H20Q22 5.5 22 7.5V16.5Q22 18.5 20 18.5H4Q2 18.5 2 16.5V7.5Q2 5.5 4 5.5Z M6 10H6.5M10 10H10.5M14 10H14.5M18 10H18.5M7.5 14.5H16.5"
            case "bars": return "M5 11V17M11.5 5V19M18 8V16"
            default: return ""
            }
        }
        Shape {
            anchors.centerIn: parent
            width: 24; height: 24
            scale: glyph.extent / 24
            ShapePath {
                strokeColor: glyph.ink
                fillColor: ["play", "prev", "next"].includes(glyph.icon) ? glyph.ink : "transparent"
                strokeWidth: ["pause", "bars"].includes(glyph.icon) ? 3.2 : 1.7
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: glyph.outline }
            }
        }
    }

    component DeckButton: Rectangle {
        id: button
        required property string icon
        required property string label
        property bool prominent: false
        property bool selected: false
        property int extent: 18
        signal activated()
        implicitWidth: 34; implicitHeight: 34
        radius: Theme.materialActive ? height / 2 : Math.min(Theme.tileRadius, height / 2)
        color: prominent ? Theme.accentButton(action.containsMouse)
             : selected ? Theme.tileFill(true, action.containsMouse)
             : action.containsMouse ? Theme.chipFillHover : "transparent"
        opacity: enabled ? 1 : Theme.disabledOpacity
        scale: action.pressed && Theme.motionEnabled ? 0.96 : 1
        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
        Behavior on scale { NumberAnimation { duration: Theme.motionFeedback } }
        Glyph {
            anchors.centerIn: parent
            icon: button.icon
            extent: button.extent
            ink: button.prominent ? Theme.accentInk :
                 button.selected ? Theme.tileInk(true, action.containsMouse, false, button.color) : Theme.fg
        }
        PopupParts.BarPopupAction {
            id: action
            label: button.label
            onTriggered: button.activated()
        }
    }

    BarPopupSurface {
        id: playerCard
        host: root
        preferredWidth: root.player ? 454 : 352
        preferredHeight: (root.player ? playerRow.implicitHeight : emptyState.implicitHeight) + 2 * Theme.popupInset
        readingSurface: true
        focus: true

        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Escape) { root.dismiss(); event.accepted = true; return }
            if (!root.canControlPlayer) return
            switch (event.key) {
            case Qt.Key_Space: case Qt.Key_K:
                if (root.player.canTogglePlaying !== false) root.player.togglePlaying()
                break
            case Qt.Key_Right:
                if (event.modifiers & Qt.ShiftModifier) { if (root.player.canGoNext !== false) root.player.next() }
                else root.seekBy(5)
                break
            case Qt.Key_Left:
                if (event.modifiers & Qt.ShiftModifier) { if (root.player.canGoPrevious !== false) root.player.previous() }
                else root.seekBy(-5)
                break
            case Qt.Key_Up: root.setVolume(root.volume + 0.05); break
            case Qt.Key_Down: root.setVolume(root.volume - 0.05); break
            case Qt.Key_L: root.cycleLoop(); break
            case Qt.Key_S:
                if (root.canShuffle) root.player.shuffle = !root.player.shuffle
                break
            default: return
            }
            event.accepted = true
        }

        Flickable {
            id: mediaViewport
            anchors.fill: parent
            anchors.margins: Theme.popupInset
            contentWidth: width
            contentHeight: playerRow.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            visible: root.player !== null

            ColumnLayout {
                id: playerRow
                width: mediaViewport.width
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 7
                    Glyph {
                        icon: root.player?.isPlaying ? "bars" : "pause"
                        ink: root.player?.isPlaying ? Theme.accent : Theme.fgMuted
                        extent: 17
                        Accessible.ignored: true
                    }
                    Text {
                        id: statusText
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: root.player?.isPlaying ? I18n.t("Сейчас играет", "Now playing") : I18n.t("На паузе", "Paused")
                        elide: Text.ElideRight
                        color: Theme.glassPanelInk
                        font.family: FontConfig.family; font.bold: true; font.pixelSize: Math.round(14 * FontConfig.scale)
                    }
                    Text {
                        Layout.maximumWidth: mediaViewport.width * .35; Layout.minimumWidth: 0
                        visible: root.playersList.length <= 1
                        text: root.playerName
                        textFormat: Text.PlainText; elide: Text.ElideRight
                        color: Theme.glassPanelMutedInk
                        font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                    }
                    DeckButton {
                        icon: "close"; extent: 15
                        label: I18n.t("Закрыть", "Close")
                        onActivated: root.dismiss()
                    }
                }

                ListView {
                    id: chipsRow
                    visible: root.playersList.length > 1
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    Layout.preferredHeight: Math.max(28, Math.ceil(22 * FontConfig.scale))
                    orientation: ListView.Horizontal
                    boundsBehavior: Flickable.StopAtBounds
                    spacing: 6; clip: true
                    interactive: contentWidth > width
                    model: root.playersList
                    delegate: Rectangle {
                        id: selector
                        required property var modelData
                        readonly property bool selected: root.player === modelData
                        width: Math.min(chipsRow.width, chipText.implicitWidth + 20)
                        height: chipsRow.height
                        radius: Theme.materialActive ? height / 2 : Theme.tileRadius / 2
                        color: selected ? Theme.tileFill(true, selectorTap.containsMouse) : Theme.chipFill
                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, parent.width - 12)
                            text: selector.modelData.identity || I18n.t("Плеер", "Player")
                            textFormat: Text.PlainText; elide: Text.ElideRight
                            color: selector.selected ? Theme.tileInk(true, selectorTap.containsMouse, false, selector.color) : Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale)
                        }
                        PopupParts.BarPopupAction {
                            id: selectorTap
                            label: chipText.text
                            onTriggered: root.selectPlayer(selector.modelData.identity || "")
                        }
                    }
                }

                Rectangle {
                    id: sleeve
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    readonly property bool narrow: width < 345 * Math.min(1.2, FontConfig.scale)
                    readonly property int inset: narrow ? 9 : 12
                    readonly property int artSize: narrow ? 60 : Math.round(100 * Math.min(1.18, FontConfig.scale))
                    implicitHeight: Math.max(coverBox.visible ? artSize : 0, infoCol.implicitHeight) + inset * 2
                    color: Theme.chipFill
                    radius: Theme.tileRadius
                    RowLayout {
                        anchors.fill: parent; anchors.margins: sleeve.inset
                        spacing: sleeve.narrow ? 9 : 16
                        Rectangle {
                            id: coverBox
                            Layout.preferredWidth: sleeve.artSize; Layout.preferredHeight: sleeve.artSize
                            visible: sleeve.width > 200
                            color: Theme.surface1
                            clip: true
                            Accessible.role: Accessible.Graphic
                            Accessible.name: coverArt.status === Image.Ready ? I18n.t("Обложка альбома", "Album artwork") : I18n.t("Нет обложки", "No artwork")
                            // This sleeve is explicitly a fallback, not invented artwork.
                            Rectangle {
                                visible: coverArt.status !== Image.Ready
                                anchors.centerIn: parent
                                width: parent.width * .72; height: width; radius: width / 2
                                color: Theme.bg
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.width * .75; height: width; radius: width / 2
                                    color: "transparent"; border.color: Theme.surface1
                                }
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.width * .34; height: width; radius: width / 2
                                    color: Theme.accent
                                    Rectangle { anchors.centerIn: parent; width: 4; height: width; radius: 2; color: Theme.bg }
                                }
                            }
                            Image {
                                id: coverArt
                                anchors.fill: parent
                                source: root.visible ? root.albumArt : ""
                                sourceSize: Qt.size(384, 384)
                                asynchronous: true
                                fillMode: Image.PreserveAspectCrop
                                visible: status === Image.Ready
                            }
                        }
                        ColumnLayout {
                            id: infoCol
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            spacing: 4
                            Text {
                                id: titleText
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                text: root.trackText || I18n.t("Без названия", "Untitled track")
                                textFormat: Text.PlainText; elide: Text.ElideRight
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere; maximumLineCount: 2
                                color: Theme.glassPanelInk
                                font.family: FontConfig.family; font.bold: true
                                font.pixelSize: Math.round((sleeve.narrow ? 19 : 24) * FontConfig.scale)
                            }
                            Text {
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                id: artistLabel
                                text: root.artistText
                                visible: text.length > 0
                                textFormat: Text.PlainText; elide: Text.ElideRight
                                color: Theme.glassPanelInk
                                font.family: FontConfig.family; font.pixelSize: Math.round(14 * FontConfig.scale)
                            }
                            Text {
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                id: albumLabel
                                visible: root.albumText.length > 0
                                text: I18n.t("Альбом · ", "Album · ") + root.albumText
                                textFormat: Text.PlainText; elide: Text.ElideRight
                                color: Theme.glassPanelMutedInk
                                font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                            }
                        }
                    }
                }

                SequentialAnimation {
                    id: trackPulse
                    NumberAnimation { target: infoCol; property: "opacity"; from: 0.72; to: 1; duration: Theme.motionFeedback }
                }

                ColumnLayout {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    spacing: 0
                    Item {
                        id: seekBar
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        implicitHeight: 24
                        visible: root.positionKnown && root.length > 0
                        activeFocusOnTab: root.canSeekNow
                        Accessible.role: root.canSeekNow ? Accessible.Slider : Accessible.ProgressBar
                        Accessible.name: I18n.t("Позиция воспроизведения", "Playback position")
                        Accessible.description: visible ? root.formatTime(root.shownPos) + " / " + root.formatTime(root.length) : ""
                        Accessible.onIncreaseAction: root.seekBy(5)
                        Accessible.onDecreaseAction: root.seekBy(-5)
                        Rectangle {
                            id: rail
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: seekArea.containsMouse || root.dragging || parent.activeFocus ? 7 : 5
                            radius: height / 2
                            color: Theme.chipFillHover
                            Rectangle {
                                width: parent.width * root.progress; height: parent.height; radius: parent.radius
                                color: root.canSeekNow ? Theme.accent : Theme.fgMuted
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - width, parent.width * root.progress - width / 2))
                                width: 7; height: 15; radius: 3
                                visible: root.canSeekNow
                                color: Theme.accent
                            }
                        }
                        Rectangle { anchors.fill: parent; visible: parent.activeFocus; color: "transparent"; radius: 5; border.color: Theme.accent; border.width: Theme.focusWidth }
                        MouseArea {
                            id: seekArea
                            anchors.fill: parent; preventStealing: true; hoverEnabled: true
                            enabled: root.canSeekNow
                            cursorShape: Qt.PointingHandCursor
                            function scrub(x) { root.dragPos = Math.max(0, Math.min(root.length, x / Math.max(1, width) * root.length)) }
                            onPressed: mouse => { root.dragging = true; scrub(mouse.x) }
                            onPositionChanged: mouse => { if (pressed) scrub(mouse.x) }
                            onCanceled: root.dragging = false
                            onReleased: { if (root.dragging && root.canSeekNow) root.seekToPosition(root.dragPos); root.dragging = false }
                            onWheel: wheel => root.seekTo(root.progress + (wheel.angleDelta.y > 0 ? .03 : -.03))
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        Text {
                            id: elapsedText
                            visible: root.positionKnown
                            text: visible ? root.formatTime(root.shownPos) : ""
                            color: Theme.glassPanelInk
                            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            id: durationText
                            Layout.minimumWidth: 0
                            text: root.length > 0 ? (root.positionKnown ? "" : I18n.t("Длительность · ", "Duration · ")) + root.formatTime(root.length)
                                                  : I18n.t("Длительность неизвестна", "Duration unknown")
                            elide: Text.ElideRight
                            color: Theme.glassPanelMutedInk
                            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                        }
                    }
                }

                RowLayout {
                    id: transport
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    readonly property bool compact: width < 300
                    spacing: compact ? 2 : 6
                    DeckButton {
                        id: shuffleBtn
                        icon: "shuffle"; label: I18n.t("Перемешивание", "Shuffle")
                        selected: root.shuffle
                        enabled: root.canShuffle
                        onActivated: root.player.shuffle = !root.player.shuffle
                    }
                    Item { Layout.fillWidth: true }
                    DeckButton {
                        id: prevBtn
                        icon: "prev"; extent: 20; label: I18n.t("Предыдущий трек", "Previous track")
                        enabled: root.canControlPlayer && root.player.canGoPrevious !== false
                        onActivated: root.player.previous()
                    }
                    DeckButton {
                        id: playBtn
                        icon: root.player?.isPlaying ? "pause" : "play"
                        label: root.player?.isPlaying ? I18n.t("Пауза", "Pause") : I18n.t("Воспроизвести", "Play")
                        implicitWidth: transport.compact ? 54 : 72
                        implicitHeight: 44; extent: 22; prominent: true
                        enabled: root.canControlPlayer && root.player.canTogglePlaying !== false
                        onActivated: root.player.togglePlaying()
                    }
                    DeckButton {
                        id: nextBtn
                        icon: "next"; extent: 20; label: I18n.t("Следующий трек", "Next track")
                        enabled: root.canControlPlayer && root.player.canGoNext !== false
                        onActivated: root.player.next()
                    }
                    Item { Layout.fillWidth: true }
                    DeckButton {
                        id: loopBtn
                        icon: root.loopState === 1 ? "repeat1" : "repeat"
                        label: I18n.t("Повтор: ", "Repeat: ") + root.loopLabel
                        selected: root.loopState !== 0
                        enabled: root.canLoop
                        onActivated: root.cycleLoop()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 1
                    color: Theme.chipFillHover; Accessible.ignored: true
                }
                RowLayout {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    spacing: 10
                    RowLayout {
                        id: volumeGroup
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        spacing: 7
                        visible: root.hasVolume
                        DeckButton {
                            id: muteBtn
                            enabled: root.canVolume
                            icon: root.volume > 0 ? "sound" : "muted"
                            extent: 17
                            label: root.volume > 0 ? I18n.t("Выключить звук", "Mute") : I18n.t("Включить звук", "Unmute")
                            onActivated: root.toggleMute()
                        }
                        Text {
                            visible: mediaViewport.width >= 310 * FontConfig.scale
                            text: I18n.t("Громкость", "Volume")
                            color: Theme.glassPanelMutedInk
                            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                        }
                        Item {
                            id: volumeSlider
                            Layout.fillWidth: true; Layout.minimumWidth: 12
                            implicitHeight: 28
                            enabled: root.canVolume
                            activeFocusOnTab: enabled
                            Accessible.role: root.canVolume ? Accessible.Slider : Accessible.ProgressBar
                            Accessible.name: I18n.t("Громкость плеера", "Player volume")
                            Accessible.description: percentText.text
                            Accessible.onIncreaseAction: root.setVolume(root.volume + .05)
                            Accessible.onDecreaseAction: root.setVolume(root.volume - .05)
                            Keys.onLeftPressed: root.setVolume(root.volume - .05)
                            Keys.onRightPressed: root.setVolume(root.volume + .05)
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width; height: 4; radius: 2; color: Theme.chipFillHover
                                Rectangle {
                                    width: Math.max(0, Math.min(1, root.volume)) * parent.width
                                    height: parent.height; radius: parent.radius; color: Theme.glassPanelMutedInk
                                }
                            }
                            Rectangle { anchors.fill: parent; visible: parent.activeFocus; color: "transparent"; radius: 5; border.color: Theme.accent; border.width: Theme.focusWidth }
                            MouseArea {
                                id: volumeArea
                                anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
                                onPressed: mouse => root.setVolume(mouse.x / Math.max(1, width))
                                onPositionChanged: mouse => { if (pressed) root.setVolume(mouse.x / Math.max(1, width)) }
                                onWheel: wheel => root.setVolume(root.volume + (wheel.angleDelta.y > 0 ? .05 : -.05))
                            }
                        }
                        Text {
                            id: percentText
                            text: Math.round(root.volume * 100) + "%"
                            color: Theme.glassPanelMutedInk
                            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                        }
                    }
                    Item { Layout.fillWidth: true; visible: !root.hasVolume }
                    DeckButton {
                        id: shortcutsBtn
                        icon: "keys"; extent: 17
                        label: I18n.t("Клавиши управления", "Keyboard shortcuts")
                        selected: root.shortcutsOpen
                        onActivated: root.shortcutsOpen = !root.shortcutsOpen
                    }
                }
                Text {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    visible: root.shortcutsOpen
                    text: !root.canControlPlayer ? I18n.t("Плеер доступен только для чтения. Esc: закрыть.", "This player is read-only. Esc: close.")
                        : I18n.t("Пробел/K: пауза · ←/→: 5 с · Shift+←/→: трек · ↑/↓: громкость · S: перемешать · L: повтор",
                                  "Space/K: pause · ←/→: 5 s · Shift+←/→: track · ↑/↓: volume · S: shuffle · L: repeat")
                    color: Theme.glassPanelMutedInk
                    wrapMode: Text.WordWrap
                    font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                }
            }
        }

        StatusMessage {
            id: emptyState
            anchors.centerIn: parent
            visible: root.player === null
            width: Math.max(1, parent.width - 2 * Theme.popupInset)
            icon: "󰎆"; iconSize: 28
            title: I18n.t("Ничего не играет", "Nothing playing")
            hint: I18n.t("Запустите музыку или видео в плеере с поддержкой MPRIS.", "Play music or a video in an MPRIS player.")
        }
    }
}
