// Real auto-refresh flow, with the daemon state changed by the Python test.
import QtQuick
import Quickshell
import "../shell"

ShellRoot {
    id: root
    property int step: 0
    property int ticks: 0
    property int namedTicks: 0
    ControlCenter { id: center }
    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            root.ticks++
            if (root.ticks > 280) {
                console.error("WALLPAPER_FAIL timeout", root.step, Theme.matugenColors.sourceColor)
                Qt.quit()
                return
            }
            if (root.step === 0 && root.ticks > 8) {
                Theme.sheenEnabled = false
                center.applyColorPreset(center.colorPresetById("wallpaper"), "light")
                root.step = 1
            } else if (root.step === 1 && center.themeApplyStatus === "ok"
                       && Theme.matugenColors.sourceColor === "#f2925b") {
                console.log("WALLPAPER_OK live-peach")
                root.step = 2
            } else if (root.step === 2 && Theme.matugenColors.sourceColor === "#1454bf") {
                console.log("WALLPAPER_OK auto-blue")
                center.applyColorPreset(center.colorPresetById("nord"), "light")
                root.step = 3
            } else if (root.step === 3 && center.activeColorPreset === "nord"
                       && Theme.matugenColors.sourceColor === "#5e81ac") {
                console.log("WALLPAPER_OK named-nord")
                root.step = 4
            } else if (root.step === 4) {
                root.namedTicks++
                if (center.activeColorPreset !== "nord" || Theme.matugenColors.sourceColor !== "#5e81ac") {
                    console.error("WALLPAPER_FAIL named preset changed")
                    Qt.quit()
                    return
                }
                if (root.namedTicks > 65) {
                    if (center.themeApplyStatus !== "" || center.themeApplyMessage !== "" || center.themeWallpaperPath !== "") {
                        console.error("WALLPAPER_FAIL stale wallpaper path or apply banner")
                        Qt.quit()
                        return
                    }
                    console.log("WALLPAPER_ALL_OK")
                    Qt.quit()
                    return
                }
            }
        }
    }
}
