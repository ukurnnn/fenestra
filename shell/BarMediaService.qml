pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "player-selection.js" as PlayerSelection

BarService {
    id: root
    property var player: null
    // All bars share the same player popup, including its pinned source.
    readonly property var popup: views.find(view => !!view?.popup)?.popup ?? null
    onPopupChanged: if (popup) updatePlayer()
    property string localPinnedId: ""
    property string trackText: ""
    property string artistText: ""
    property string albumText: ""
    property string albumArt: ""
    property real position: 0
    property real length: 0
    property string mediaAccentHex: ""
    readonly property int staleGraceMs: 2500
    property bool pendingStale: false
    property bool switchPending: false
    readonly property bool playing: player ? player.isPlaying : false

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
        for (let k = 0; k < players.length; k++) {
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

    function updatePlayer() {
        var players = Mpris.players ? Mpris.players.values : []
        var pinned = (root.popup && root.popup.pinnedId) ? root.popup.pinnedId : root.localPinnedId
        var selection = PlayerSelection.choose(players, pinned, function(p) { return root.isFreshPlayer(p) })
        var chosen = selection.player
        root.switchPending = selection.changing === true
        if (root.switchPending) switchTimer.restart()
        if (root.popup && selection.pinnedId !== root.popup.pinnedId) root.popup.pinnedId = selection.pinnedId
        root.localPinnedId = selection.pinnedId

        if (chosen && playerIsListed(chosen)) {
            root.pendingStale = false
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
        if (!root.pendingStale) {
            // Metadata can disappear briefly between tracks. Start one grace
            // period at that transition, not a heartbeat for every paused player.
            root.pendingStale = true
            retryTimer.restart()
        }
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
        running: root.requested && root.player !== null && root.playing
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
        interval: root.staleGraceMs
        repeat: false
        running: root.pendingStale
        onTriggered: {
            root.updatePlayer()
            if (root.pendingStale) root.clearTrack()
        }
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

    onTrackTextChanged: {
        if (trackText !== "") retryTimer2.restart()
    }
}
