import QtQml
import Quickshell.Services.Mpris
import "Indicators.js" as Indicators

// Only the playback bit crosses into the lock UI: no player identity,
// track metadata, cover art, transport controls, or polling timer.
QtObject {
    readonly property bool playing: Indicators.mediaPlaying(Mpris.players.values)
}
