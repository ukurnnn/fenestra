pragma Singleton
import QtQuick
import Quickshell.Services.Pipewire

QtObject {
    id: activity
    // A configured input or a nonzero gain is not evidence of recording.
    // Ignore playback, sink monitors and paused recording clients.
    function isCapture(link) {
        return !!link?.source?.audio && !link.source.isSink && !link.source.isStream
            && !!link.target?.isStream && !!link.target.isSink
    }
    function live(link) {
        return isCapture(link) && link.state === PwLinkState.Active && link.source.audio.muted === false
    }
    readonly property var inputs: Pipewire.links.values.filter(isCapture)
    readonly property PwObjectTracker tracker: PwObjectTracker { objects: activity.inputs }
    readonly property bool inUse: inputs.some(live)
}
