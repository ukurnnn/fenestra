// Isolated integration fixture exercising the real Control Center palette code.
import QtQuick
import Quickshell
import "../shell"

ShellRoot {
    id: root
    property int step: 0
    property int waitTicks: 0
    ControlCenter { id: center }
    function check(ok, label) {
        if (!ok) {
            console.error("MATUGEN_FAIL", label)
            Qt.quit()
        }
        return ok
    }
    function verify(mode) {
        const p = Theme.matugenColors
        if (!check(Theme.nativeMaterialRoles, "native roles " + mode)) return false
        if (!check(p.sourceColor === "#1454bf", "source seed")) return false
        for (const style of ["glass", "classic", "material"]) {
            Theme.uiStyle = style
            if (!check(Theme.bg.toString() === p.bg, style + " bg")) return false
            if (!check(Theme.accent.toString() === p.accent, style + " accent")) return false
            if (style === "material") {
                if (!check(Theme.primaryContainer.toString() === p.materialPrimaryContainer, "container")) return false
                if (!check(Theme.accentInk.toString() === p.materialOnPrimary, "primary ink")) return false
            }
        }
        console.log("MATUGEN_OK", mode, p.bg, p.accent)
        return true
    }
    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            root.waitTicks++
            if (root.waitTicks > 180) {
                console.error("MATUGEN_FAIL timeout", root.step, center.themeApplyStatus)
                Qt.quit()
                return
            }
            if (root.step === 0 && root.waitTicks > 8) {
                root.step = 1
                Theme.sheenEnabled = false
                center.wallpaperColorMode = "dark"
                center.applyColorPreset(center.colorPresets[0])
            } else if (root.step === 1 && center.themeApplyStatus === "error") {
                root.check(false, center.themeApplyMessage)
            } else if (root.step === 1 && center.themeApplyStatus === "ok" && Theme.nativeMaterialRoles) {
                if (!root.verify("dark")) return
                root.step = 2
                center.wallpaperColorMode = "light"
                center.applyColorPreset(center.colorPresets[0])
            } else if (root.step === 2 && center.themeApplyStatus === "error") {
                root.check(false, center.themeApplyMessage)
            } else if (root.step === 2 && center.themeApplyStatus === "ok" && Theme.materialLight) {
                if (!root.verify("light")) return
                root.step = 3
                Qt.quit()
            }
        }
    }
}
