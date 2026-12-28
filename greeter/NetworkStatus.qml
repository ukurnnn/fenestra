import QtQml
import Quickshell.Networking

// Read-only link state. Do not query SSIDs, initiate scans or probe the Internet.
QtObject {
    readonly property int state: Networking.devices.values.some(device => device.connected)
        ? 1 : Networking.devices.values.length ? 0 : -1
}
