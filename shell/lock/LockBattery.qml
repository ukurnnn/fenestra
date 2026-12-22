import QtQml
import Quickshell.Services.UPower
import "Indicators.js" as Indicators

// Optional: the locker must still load without the UPower QML plugin or daemon.
QtObject {
    readonly property var device: UPower.displayDevice
    readonly property int percent: Indicators.batteryPercent(device, UPowerDeviceType.Battery, UPowerDeviceState.Unknown)
    readonly property bool charging: percent >= 0 && device.state === UPowerDeviceState.Charging
}
