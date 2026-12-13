import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "player-selection.js" as PlayerSelection

Item {
    id: root
    implicitWidth: contentRow.implicitWidth + 8
    implicitHeight: 40

    property var player: null
    property var popup: null
    property var playersList: []
    property string localPinnedId: ""
    property string trackText: ""
    property string artistText: ""
    property string albumText: ""
    property string albumArt: ""
    property real position: 0
    property real length: 0
    property string mediaAccentHex: ""
    property int lastFreshAt: 0
    readonly property int staleGraceMs: 2500
    property bool pendingStale: false
    property bool switchPending: false
    readonly property real progress: (length > 0 && position >= 0) ? Math.max(0, Math.min(1, position / length)) : 0
    readonly property bool playing: player ? player.isPlaying : false
    readonly property bool hasTrack: trackText !== "" || artistText !== ""
    readonly property int activeIndex: playersList.indexOf(player)
    readonly property string sourceName: player ? (player.identity || "Медиа") : ""

    function formatTime(sec) {
        if (sec === undefined || sec === null || isNaN(sec) || sec < 0) sec = 0
        var total = Math.floor(sec)
        var h = Math.floor(total / 3600)
        var m = Math.floor((total % 3600) / 60)
        var s = total % 60
        if (h > 0) return h + ":" + (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
        return m + ":" + (s < 10 ? "0" : "") + s
    }

    Component.onCompleted: updatePlayer()

    function artFilePath(url) {
        if (!url) return ""
        var p = url.toString()
        if (p.indexOf("file://") === 0) p = p.substring(7)
        try { p = decodeURIComponent(p) } catch (e) {}
        return p
    }

    function updateMediaAccentState() {
        if (root.playing && root.mediaAccentHex !== "") {
            Theme.setMediaAccent(root.mediaAccentHex, true)
        } else {
            Theme.setMediaAccent(Theme.accent, false)
        }
    }

    function clearTrack() {
        root.player = null
        root.trackText = ""
        root.artistText = ""
        root.albumText = ""
        root.albumArt = ""
        root.position = 0
        root.length = 0
        root.mediaAccentHex = ""
        root.pendingStale = false
        updateMediaAccentState()
    }

    function playerIsListed(candidate) {
        var players = Mpris.players ? Mpris.players.values : []
        for (var k = 0; k < players.length; k++) {
            if (players[k] === candidate) return true
        }
        return false
    }

    function isFreshPlayer(candidate) {
        if (!candidate) return false
        if (candidate.playbackState === MprisPlaybackState.Stopped) return false
        return ((candidate.trackTitle && candidate.trackTitle !== "") ||
                (candidate.trackArtist && candidate.trackArtist !== ""))
    }

    function refreshFreshTimestamp() {
        if (root.player && playerIsListed(root.player) && isFreshPlayer(root.player)) {
            root.lastFreshAt = Date.now()
        }
    }

    function cycleSource() {
        var players = root.playersList || []
        if (players.length < 2) return
        var next = players[(root.activeIndex + 1) % players.length]
        var identity = String(next.identity || "")
        root.localPinnedId = identity
        if (root.popup && typeof root.popup.selectPlayer === "function") root.popup.selectPlayer(identity)
        root.updatePlayer()
    }

    function updatePlayer() {
        var players = Mpris.players ? Mpris.players.values : []
        var pinned = (root.popup && root.popup.pinnedId) ? root.popup.pinnedId : root.localPinnedId
        var selection = PlayerSelection.choose(players, pinned, function(p) { return root.isFreshPlayer(p) })
        var chosen = selection.player
        root.playersList = PlayerSelection.candidates(players, function(p) { return root.isFreshPlayer(p) })
        root.switchPending = selection.changing === true
        if (root.switchPending) switchTimer.restart()
        if (root.popup && selection.pinnedId !== root.popup.pinnedId) root.popup.pinnedId = selection.pinnedId
        root.localPinnedId = selection.pinnedId

        if (chosen && playerIsListed(chosen)) {
            root.pendingStale = false
            root.lastFreshAt = Date.now()
            root.player = chosen
            root.trackText = chosen.trackTitle || ""
            root.artistText = chosen.trackArtist || ""
            root.albumText = chosen.trackAlbum || ""
            root.albumArt = chosen.trackArtUrl || ""
            root.length = chosen.length || 0
            root.position = chosen.position || 0
            updateMediaAccentState()
            return
        }

        if (root.player === null && root.trackText === "" && root.artistText === "") {
            root.pendingStale = false
            return
        }
        root.pendingStale = true
        if (Date.now() - root.lastFreshAt >= root.staleGraceMs) {
            clearTrack()
            return
        }
        retryTimer.restart()
    }


    onAlbumArtChanged: {
        var p = artFilePath(root.albumArt)
        if (p !== "" && p.indexOf("/") !== -1) {
            artColorProc.path = p
            artColorProc.command = ["python3", "-c", "import colorsys,sys;from PIL import Image;im=Image.open(sys.argv[1]).convert('RGB').resize((24,24));px=list(im.getdata());n=len(px);r=sum(p[0] for p in px)/n;g=sum(p[1] for p in px)/n;b=sum(p[2] for p in px)/n;h,l,s=colorsys.rgb_to_hls(r/255,g/255,b/255);s=min(1,max(0.35,s*1.35));l=max(0.35,min(0.62,l));rr,gg,bb=colorsys.hls_to_rgb(h,l,s);print('#%02x%02x%02x'%(int(rr*255),int(gg*255),int(bb*255)))", p]
            artColorProc.running = true
        } else {
            root.mediaAccentHex = ""
            updateMediaAccentState()
        }
    }

    onPlayingChanged: updateMediaAccentState()

    Connections {
        target: Mpris.players
        function onValuesChanged() { root.updatePlayer() }
    }

    // Mpris.players меняется только при появлении/исчезновении плеера.
    // Старт/пауза в другом приложении — сигнал самого плеера, поэтому
    // слушаем всех, иначе бар не узнает, что заиграл другой источник.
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
        target: root.popup
        ignoreUnknownSignals: true
        function onPinnedIdChanged() { root.updatePlayer() }
        function onPlayerChanged() { root.updatePlayer() }
    }

    Connections {
        target: root.player
        ignoreUnknownSignals: true
        function onPostTrackChanged() { retryTimer.restart(); retryTimer2.restart() }
        function onIsPlayingChanged() { root.updatePlayer() }
        function onPlaybackStateChanged() { root.updatePlayer() }
        function onTrackArtUrlChanged() { root.updatePlayer() }
        function onTrackTitleChanged() { root.updatePlayer() }
        function onTrackArtistChanged() { root.updatePlayer() }
        function onPositionChanged() { if (root.player) root.position = root.player.position || 0 }
        function onLengthChanged() { root.length = root.player ? (root.player.length || 0) : 0 }
    }

    Timer {
        interval: 1000
        running: root.player !== null && root.playing
        repeat: true
        onTriggered: {
            if (root.player) {
                root.position = root.player.position || 0
                root.length = root.player.length || 0
            }
        }
    }

    Timer { id: retryTimer; interval: 350; repeat: false; onTriggered: root.updatePlayer() }
    Timer { id: retryTimer2; interval: 900; repeat: false; onTriggered: root.updatePlayer() }

    // Правило выбора держит смену плеера 300 мс; переспрашиваем чуть позже,
    // чтобы бар переключился сразу после истечения задержки.
    Timer {
        id: switchTimer
        interval: 320
        repeat: false
        onTriggered: root.updatePlayer()
    }

    Timer {
        id: freshnessTimer
        interval: 500
        repeat: true
        running: root.pendingStale
        onTriggered: root.updatePlayer()
    }

    Timer {
        id: freshWatchTimer
        interval: 1000
        repeat: true
        running: root.player !== null && !root.pendingStale
        onTriggered: root.refreshFreshTimestamp()
    }

    Process {
        id: artColorProc
        property string path: ""
        command: ["bash", "-c", "true"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var c = (this.text || "").trim()
                if (/^#[0-9a-fA-F]{6}$/.test(c)) root.mediaAccentHex = c
                else root.mediaAccentHex = ""
                root.updateMediaAccentState()
            }
        }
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
            Behavior on border.color { ColorAnimation { duration: 150 } }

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
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 14
                visible: root.albumArt === ""
            }

            MouseArea {
                id: coverArea
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.popup.visible = !root.popup.visible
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
                    width: Math.min(implicitWidth, 220)
                    text: root.trackText !== "" ? root.trackText : (root.player ? (root.player.identity || "Медиа") : "Ничего не играет")
                    color: root.hasTrack ? (trackArea.containsMouse ? Theme.accent : Theme.fg) : Theme.fgMuted
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 13
                    font.bold: root.hasTrack
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                Row {
                    id: metaRow
                    spacing: 5
                    visible: root.artistText !== "" || (root.length > 0 && root.hasTrack)

                    Text {
                        width: visible ? Math.min(implicitWidth, 140) : 0
                        text: root.artistText
                        visible: root.artistText !== ""
                        color: Theme.fgMuted
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Text {
                        visible: root.artistText !== "" && root.length > 0
                        text: "·"
                        color: Theme.overlay
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 10
                    }

                    Text {
                        visible: root.length > 0
                        text: root.formatTime(root.position) + " / " + root.formatTime(root.length)
                        color: Theme.fgMuted
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 10
                    }
                }
            }

            MouseArea {
                id: trackArea
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.popup.visible = !root.popup.visible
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
            Behavior on color { ColorAnimation { duration: 120 } }
            Text {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: root.playing ? 0 : 1
                text: root.playing ? "󰏤" : "󰐊"
                color: playArea.containsMouse ? Theme.accent : Theme.fg
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 14
                Behavior on color { ColorAnimation { duration: 120 } }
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

        Rectangle {
            id: sourceChip
            anchors.verticalCenter: parent.verticalCenter
            visible: root.playersList.length > 1
            width: Math.min(110, Math.max(50, sourceLabel.implicitWidth + 14))
            height: 22
            radius: 11
            color: sourceArea.containsMouse ? Theme.chipFillHover : Theme.chipFill
            border.color: Theme.chipFillHover
            border.width: 1
            Behavior on color { ColorAnimation { duration: 120 } }

            Text {
                id: sourceLabel
                anchors.centerIn: parent
                width: Math.max(1, sourceChip.width - 12)
                text: root.sourceName
                color: Theme.accent
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 10
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                maximumLineCount: 1
            }

            MouseArea {
                id: sourceArea
                anchors.fill: parent
                anchors.margins: -3
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.cycleSource()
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
            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutQuad } }
            Behavior on color { ColorAnimation { duration: 200 } }
        }
    }

    onTrackTextChanged: {
        if (trackText !== "") retryTimer2.restart()
    }
}
