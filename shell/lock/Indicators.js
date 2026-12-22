// Quickshell UPower exposes charge as a fraction. Unknown state is not 0%.
function batteryPercent(device, batteryType, unknownState) {
    if (!device || !device.ready || !device.isPresent || device.type !== batteryType
            || device.state === unknownState || !Number.isFinite(device.percentage)
            || device.percentage < 0 || device.percentage > 1) return -1
    return Math.round(100 * device.percentage)
}

function mediaPlaying(players) {
    if (!players) return false
    for (let i = 0; i < players.length; ++i)
        if (players[i] && players[i].isPlaying) return true
    return false
}
