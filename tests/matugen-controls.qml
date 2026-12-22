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
        const seed = Quickshell.env("FENESTRA_TEST_SOURCE_COLOR") || "#1454bf"
        if (!check(p.sourceColor === seed, "source seed " + p.sourceColor)) return false
        for (const style of ["glass", "classic", "material"]) {
            Theme.uiStyle = style
            if (!check(Theme.bg.toString() === p.bg, style + " bg")) return false
            if (!check(Theme.accent.toString() === p.accent, style + " accent")) return false
            if (!check(Theme.teal.toString() === p.accent2, style + " player control ink")) return false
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
                Theme.sheenEnabled = false
                center.visible = true
                center.openPage("colors")
                root.step = -1
            } else if (root.step === -1 && center.gridNavigation?.count > 5 && !center.themeApplyBusy) {
                // Use the same focus/activation path as Enter on Automatic colors.
                center.navZone = "content"
                center.contentFocusIndex = 5
                center.activateFocused()
                root.step = 1
            } else if (root.step === 1 && center.themeApplyStatus === "error") {
                root.check(false, center.themeApplyMessage)
            } else if (root.step === 1 && center.themeApplyStatus === "ok" && Theme.nativeMaterialRoles) {
                if (!root.verify("dark")) return
                root.step = 2
                center.contentFocusIndex = 4 // universal Light/Dark switch
                center.activateFocused()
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
