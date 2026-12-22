pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../shell"
import "../shell/controlcenter"

ShellRoot {
    Item {
        id: host
        width: 580
        height: 440
        property string currentPage: "extensions"
        property var activePage: manager
        property string navZone: "content"
        property int contentFocusIndex: 1
        property color labelInk: "white"
        property color detailInk: "lightgray"
        CCExtensionsPage { id: manager; cc: host }
    }
    Timer {
        interval: 60
        running: true
        repeat: true
        property int stage: 0
        property int attempts: 0
        onTriggered: {
            if (++attempts > 150) { console.error("extension fixture timed out at", stage); return Qt.quit() }
            if (!ExtensionService.loaded || ExtensionService.busy) return
            if (Quickshell.env("FENESTRA_TEST_BROKER_FAILURE") === "1") {
                if (ExtensionService.error === "broker" && !ExtensionService.launcherAliases.length)
                    console.log("EXTENSION_FAILURE_CONTAINED")
                return Qt.quit()
            }
            const card = manager.gridNavigation.itemAt(2)
            if (!card || card.modelData.id !== "fenestra.studio") return
            if (stage === 0) {
                if (manager.gridNavigation.count !== 4 || ExtensionService.launcherAliases.length
                    || !ExtensionService.entries[2].error) return
                stage++
                card.activate()
            } else if (stage === 1) {
                if (ExtensionService.pageForAlias("fenestra.studio/palette") !== "studio") return
                stage++
                card.activate()
            } else if (!ExtensionService.launcherAliases.length && !ExtensionService.pageForAlias("fenestra.studio/palette")) {
                console.log("EXTENSION_MANAGER_OK")
                Qt.quit()
            }
        }
    }
}
