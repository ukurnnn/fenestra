import QtQuick
import Quickshell.Services.UPower

// Only used when the existing service detects a functioning power-profiles-daemon.
QtObject {
    id: observer
    // PowerProfiles starts with a default enum before D-Bus replies. Use the existing
    // confirmed backend reading until the daemon reports its first change.
    property bool received: false
    readonly property Connections events: Connections {
        target: PowerProfiles
        function onProfileChanged() { observer.received = true }
    }
    readonly property string profileName: {
        switch (PowerProfiles.profile) {
        case PowerProfile.PowerSaver: return "power-saver"
        case PowerProfile.Balanced: return "balanced"
        case PowerProfile.Performance: return "performance"
        default: return ""
        }
    }
}
