import QtQml
import Quickshell.Bluetooth

// Optional Quickshell plugin. Watches BlueZ notifications, never starts a scan
// or connects a device. Kept outside the main component so other builds work.
QtObject {
    readonly property int connectedCount: Bluetooth.devices.values.filter(d => d && d.connected).length
}
