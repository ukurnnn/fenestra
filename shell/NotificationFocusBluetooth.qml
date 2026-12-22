import QtQuick
import Quickshell.Bluetooth

// Optional observer. No scans, pairing, adapter changes or device writes.
QtObject {
    readonly property var addresses: {
        const out = []
        for (const device of Bluetooth.devices.values) {
            if (device.connected && device.adapter && device.adapter.enabled) out.push(device.address.toUpperCase())
        }
        return out
    }
}
