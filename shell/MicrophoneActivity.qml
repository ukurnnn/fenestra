pragma Singleton
import QtQuick
import Quickshell.Services.Pipewire

QtObject {
    id: activity
    // A configured input or a nonzero gain is not evidence of recording.
    // Ignore playback, sink monitors and paused recording clients.
    function isCapture(link) {
        // Link direction identifies the recording client. Input streams
        // such as pw-record can report isSink=false on Quickshell.
        return !!link?.source?.audio && !link.source.isSink && !link.source.isStream
            && !!link.target?.isStream
    }
    function live(link) {
        return isCapture(link) && link.state === PwLinkState.Active && link.source.audio.muted === false
    }
    readonly property var inputs: Pipewire.links.values.filter(isCapture)
    readonly property PwObjectTracker tracker: PwObjectTracker {
        objects: activity.inputs.concat([...new Set(activity.inputs.map(link => link.source))])
    }
    readonly property bool inUse: inputs.some(live)
}
