import QtQuick
import Quickshell
import "../shell"

ShellRoot {
    id: fixture
    readonly property var diag: diagnosticLoader.item
    Item {
        id: host
        width: 520; height: 330
        property string currentPage: "general"
        property string navZone: "content"
        property int contentFocusIndex: 0
        readonly property var activePage: fixture.diag
        Loader {
            id: diagnosticLoader
            anchors.fill: parent
            Component.onCompleted: setSource("controlcenter/CCDiagnosticsPage.qml", { cc: host })
        }
    }
    Timer {
        property int step: 0
        property int spins: 0
        interval: 60
        running: true
        repeat: true
        function check(condition, message) {
            if (!condition) throw new Error(message)
        }
        onTriggered: {
            try {
                check(spins++ < 110, "fixture timeout in step " + step)
                if (step === 0) {
                    if (!CompositorService.streamConnected || CompositorService.layoutLabel !== "RU" || !CompositorService.focusedWindow) return
                    check(CompositorService.focusedScreen.name === "LEFT", "initial screen")
                    check(CompositorService.focusedWindow.id === 8, "initial window snapshot")
                    check(fixture.diag.checkedAt === 0 && !fixture.diag.snapshot && !fixture.diag.details.length, "hidden probe")
                    const activate = (id, focused) => NiriService.handleNiriEvent({ WorkspaceActivated: { id, focused } })
                    activate(202, true)
                    check(CompositorService.focusedScreen.name === "RIGHT", "focus did not cross outputs")
                    check(CompositorService.allWorkspaces.filter(w => w.is_focused).length === 1, "duplicate focus")
                    activate(102, false)
                    check(CompositorService.focusedScreen.name === "RIGHT", "background activation stole focus")
                    check(CompositorService.allWorkspaces.filter(w => w.is_active).length === 2, "lost per-output activation")
                    activate(654321, true)
                    check(CompositorService.focusedScreen.name === "RIGHT", "hot-unplug stale event")
                    NiriService.handleNiriEvent({ WindowOpenedOrChanged: { window: { id: 12, is_focused: true } } })
                    check(CompositorService.focusedWindow.id === 12, "stale focused window")
                    CompositorService.focusWorkspaceById(999)
                    CompositorService.focusWorkspaceById(202)
                    host.currentPage = "diagnostics"
                    step++
                } else if (step === 1) {
                    if (!fixture.diag.checkedAt) return
                    check(fixture.diag.snapshot.settings["bar-config.json"] === "invalid", "malformed override hidden")
                    check(fixture.diag.snapshot.install === "directory", "install type")
                    check(fixture.diag.screenText().indexOf("150%") >= 0, "missing Qt scale: " + fixture.diag.screenText())
                    check(fixture.diag.screenText().indexOf("100%") >= 0, "missing second scale")
                    check(fixture.diag.gridNavigation.count > 4, "keyboard navigation")
                    I18n.language = "en"
                    check(fixture.diag.details.some(row => row.title === "Niri events"), "English diagnostics")
                    host.visible = false
                    check(!fixture.diag.selected && !fixture.diag.details.length, "hidden diagnostic cards retained")
                    fixture.diag.refresh() // ignored while hidden
                    step++
                } else {
                    console.log("DIAGNOSTICS_AND_TWO_OUTPUTS_OK")
                    Qt.quit()
                }
            } catch (error) {
                console.error("DIAGNOSTICS_FIXTURE_FAILED", String(error))
                Qt.quit()
            }
        }
    }
}
