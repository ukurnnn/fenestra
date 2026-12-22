// Real Colors-page integration: mode and family are independent.
import QtQuick
import Quickshell
import "../shell"

ShellRoot {
    id: root
    property int step: 0
    property int ticks: 0
    property int index: 0
    property var cases: []
    property string expectedFamily: ""
    property string expectedMode: ""
    ControlCenter { id: center }
    function require(ok, label) {
        if (!ok) {
            console.error("COLOR_MODE_FAIL", label)
            Qt.quit()
        }
        return ok
    }
    function verify() {
        if (!require(center.activeColorPreset === expectedFamily, "family " + expectedFamily)) return false
        if (!require(center.colorMode === expectedMode, "mode " + expectedMode)) return false
        if (!require(Theme.materialLight === (expectedMode === "light"), "palette brightness " + expectedFamily)) return false
        console.log("COLOR_MODE_OK", expectedFamily, expectedMode)
        return true
    }
    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            root.ticks++
            if (root.ticks > 400) {
                root.require(false, "timeout step " + root.step + " " + center.themeApplyStatus)
                return
            }
            if (root.step === 0 && root.ticks > 8) {
                Theme.sheenEnabled = false
                Theme.uiStyle = "material"
                center.visible = true
                center.openPage("colors")
                if (!root.require(center.applyColorPresetsText('{"active":"catppuccin-latte","wallpaperMode":"dark"}', false), "legacy read")) return
                if (!root.require(center.activeColorPreset === "catppuccin" && center.colorMode === "light", "legacy migration")) return
                if (!root.require(center.colorPresets.length === 14, "14 unique families")) return
                root.expectedFamily = "catppuccin"
                root.expectedMode = "light"
                center.applyColorPreset(center.colorPresetById(root.expectedFamily))
                root.step = 1
            } else if (root.step === 1 && center.themeApplyStatus === "ok" && Theme.materialLight) {
                if (!root.verify()) return
                if (!root.require(center.gridNavigation && center.gridNavigation.count === 19, "keyboard groups")) return
                center.navZone = "content"
                center.contentFocusIndex = 4
                root.expectedMode = "dark"
                center.activateFocused()
                root.step = 2
            } else if (root.step === 2 && center.themeApplyStatus === "ok" && !Theme.materialLight) {
                if (!root.verify()) return
                // Every family, including custom dark-only schemes, works in both modes.
                const allCases = []
                for (const p of center.colorPresets) {
                    allCases.push({ family: p.id, mode: "light" })
                    allCases.push({ family: p.id, mode: "dark" })
                }
                root.cases = allCases
                root.step = 3
            } else if (root.step === 3 && !center.themeApplyBusy) {
                if (root.index === root.cases.length) {
                    console.log("COLOR_MODE_ALL_OK", root.cases.length)
                    Qt.quit()
                    return
                }
                const c = root.cases[root.index]
                root.expectedFamily = c.family
                root.expectedMode = c.mode
                center.applyColorPreset(center.colorPresetById(c.family), c.mode)
                root.step = 4
            } else if (root.step === 4 && center.themeApplyStatus === "ok" && Theme.materialLight === (root.expectedMode === "light")) {
                if (!root.verify()) return
                root.index++
                root.step = 3
            } else if (root.step > 0 && center.themeApplyStatus === "error") {
                root.require(false, center.themeApplyMessage)
            }
        }
    }
}
