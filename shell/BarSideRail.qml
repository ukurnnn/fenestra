pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

Item {
    id: rail
    required property var panelWindow
    required property var mediaSource
    required property var audioSource
    required property var networkSource
    required property var weatherSource
    required property var clockSource
    required property var activities
    signal actionRequested(string module, bool alternate)
    readonly property real cellWidth: Math.max(1, width - (BarConfig.style === "full" ? 6 : 12))
    readonly property real groupGap: 8
    readonly property real packedHeight: topGroup.implicitHeight + centerGroup.implicitHeight + endGroup.implicitHeight + 2 * groupGap + 12
    property alias backgroundItem: railBackground

    function itemFor(id) {
        for (const group of [topGroup, centerGroup, endGroup]) {
            const item = group.itemFor(id)
            if (item) return item
        }
        return null
    }
    function iconFor(id) {
        switch (id) {
        case "mpris": return mediaSource.playing ? "󰏤" : "󰐊"
        case "network": return networkSource.icon || "󰖪"
        case "volume": return audioSource.sinkAudio?.muted ? "󰝟" : "󰕾"
        case "updates": return "󰚰"
        case "recording": return "󰑋"
        case "timer": return "󰔛"
        case "devices": return "󰂯"
        case "operation": return "󰑓"
        case "dnd": return "󰂛"
        default: return BarConfig.moduleMeta[id]?.icon || "󰓃"
        }
    }
    function valueFor(id) {
        switch (id) {
        case "clock": return Qt.formatDateTime(clockSource.date, "HH:mm")
        case "window": return NiriService.focusedWindow?.title || ""
        case "mpris": return mediaSource.trackText || ""
        case "volume": return audioSource.sinkAudio ? Math.round(audioSource.sinkAudio.volume * 100) + "%" : "—"
        case "sysmon": return Math.round(SystemStats.cpuUsage) + "%"
        case "updates": return UpdatesService.lastCheck ? String(UpdatesService.count) : "—"
        case "layout": return NiriService.layoutLabel
        case "network": return networkSource.signal >= 0 ? networkSource.signal + "%" : ""
        case "power": return PowerProfileService.available ? PowerProfileService.iconFor(PowerProfileService.current || "balanced") : ""
        case "recording": return I18n.t("Стоп", "Stop")
        case "timer": return activities.timerText
        case "devices": return String(activities.deviceCount)
        case "operation": return activities.operationKind === "capture" ? I18n.t("Запись", "Video") : activities.operationKind === "packages" ? "Pacman" : "Fenestra"
        default: return ""
        }
    }

    component StatusTile: GlassSurface {
        id: tile
        property string module: ""
        readonly property string detail: rail.valueFor(module)
        width: rail.cellWidth
        implicitHeight: Math.max(32, content.implicitHeight + 10)
        height: implicitHeight
        radius: BarConfig.style === "full" ? 8 : 13
        base: mouse.containsMouse ? Theme.chipFillHover : BarConfig.style === "islands" ? Theme.glassIsland : "transparent"
        edge: BarConfig.style === "islands" ? Theme.glassEdge : "transparent"
        borderWidth: BarConfig.style === "islands" ? 1 : 0
        highlight: BarConfig.style === "islands"
        animateColor: false
        Column {
            id: content
            anchors.centerIn: parent
            width: parent.width - 6
            spacing: 2
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: rail.iconFor(tile.module)
                color: tile.module === "recording" ? Theme.red : Theme.fg
                font.family: FontConfig.family
                font.pixelSize: Math.round(16 * FontConfig.scale)
            }
            Text {
                visible: tile.detail !== ""
                width: parent.width
                text: tile.detail
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                color: Theme.fgMuted
                font.family: FontConfig.family
                font.pixelSize: Math.round(10 * FontConfig.scale)
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => rail.actionRequested(tile.module, m.button === Qt.RightButton)
        }
    }

    component WorkspacesTile: GlassSurface {
        id: tile
        property string module: "workspaces"
        width: rail.cellWidth
        height: implicitHeight
        implicitHeight: list.implicitHeight + 10
        radius: 13
        base: BarConfig.style === "islands" ? Theme.glassIsland : "transparent"
        edge: BarConfig.style === "islands" ? Theme.glassEdge : "transparent"
        borderWidth: BarConfig.style === "islands" ? 1 : 0
        highlight: BarConfig.style === "islands"
        animateColor: false
        Column {
            id: list
            anchors.centerIn: parent
            spacing: 4
            Repeater {
                model: NiriService.allWorkspaces.filter(w => !rail.panelWindow.screen?.name || w.output === rail.panelWindow.screen.name)
                delegate: Rectangle {
                    id: dot
                    required property var modelData
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(tile.width - 8, Math.round(36 * FontConfig.scale))
                    height: Math.round(26 * FontConfig.scale)
                    radius: height / 2
                    color: dot.modelData.is_active ? Theme.accent : hit.containsMouse ? Theme.chipFillHover : Theme.chipFill
                    border.color: dot.modelData.is_urgent ? Theme.red : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: dot.modelData.idx
                        color: dot.modelData.is_active ? Theme.accentInk : Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(11 * FontConfig.scale)
                        font.bold: dot.modelData.is_active
                    }
                    Rectangle {
                        visible: NiriService.workspaceOccupied(dot.modelData.id)
                        width: 3; height: 3; radius: 1.5
                        color: dot.modelData.is_active ? Theme.accentInk : Theme.accent
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                    MouseArea {
                        id: hit
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (typeof NiriService.focusWorkspaceById === "function") NiriService.focusWorkspaceById(dot.modelData.id)
                            else NiriService.focusWorkspace(dot.modelData.idx)
                        }
                    }
                }
            }
        }
    }

    component TrayTile: GlassSurface {
        property string module: "tray"
        width: rail.cellWidth
        implicitHeight: icons.implicitHeight + 12
        height: implicitHeight
        visible: icons.implicitHeight > 0
        radius: 13
        base: BarConfig.style === "islands" ? Theme.glassIsland : "transparent"
        edge: BarConfig.style === "islands" ? Theme.glassEdge : "transparent"
        borderWidth: BarConfig.style === "islands" ? 1 : 0
        highlight: BarConfig.style === "islands"
        animateColor: false
        TrayModule {
            id: icons
            anchors.centerIn: parent
            vertical: true
            panelWindow: rail.panelWindow
        }
    }

    component ModuleGroup: Column {
        id: group
        property var modules: []
        width: rail.cellWidth
        spacing: BarConfig.style === "islands" ? 5 : 2
        function itemFor(id) {
            for (let i = 0; i < slots.count; i++) {
                const slot = slots.itemAt(i)
                if (slot?.modelData === id) return slot.item
            }
            return null
        }
        Repeater {
            id: slots
            model: group.modules
            delegate: Loader {
                id: slot
                required property string modelData
                width: group.width
                height: item && item.visible ? item.implicitHeight : 0
                sourceComponent: modelData === "workspaces" ? workspacesComponent
                    : modelData === "tray" ? trayComponent : statusComponent
                onLoaded: item.module = modelData
                Component { id: workspacesComponent; WorkspacesTile {} }
                Component { id: trayComponent; TrayTile {} }
                Component { id: statusComponent; StatusTile {} }
            }
        }
    }

    Flickable {
        id: scroller
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: Math.max(height, rail.packedHeight)
        boundsBehavior: Flickable.StopAtBounds

        Item {
            id: layout
            width: scroller.width
            height: scroller.contentHeight
            readonly property bool floating: BarConfig.style === "dynamic"
            readonly property real startY: floating ? (height - rail.packedHeight) / 2 + 6 : 6
            readonly property real endY: floating ? centerGroup.y + centerGroup.implicitHeight + rail.groupGap
                : height - endGroup.implicitHeight - 6
            GlassSurface {
                id: railBackground
                x: BarConfig.style === "full" ? 0 : 4
                width: parent.width - 2 * x
                y: layout.floating ? Math.max(0, layout.startY - 5) : BarConfig.style === "full" ? 0 : 3
                height: layout.floating ? rail.packedHeight - 2 : parent.height - 2 * y
                radius: BarConfig.style === "full" ? 0 : 20
                visible: BarConfig.style !== "islands"
                base: Theme.glassPanel
                edge: Theme.glassBorder
                borderWidth: BarConfig.style === "full" ? 0 : 1
                highlight: BarConfig.style !== "full"
                animateColor: false
            }
            ModuleGroup {
                id: topGroup
                anchors.horizontalCenter: parent.horizontalCenter
                y: layout.startY
                modules: BarConfig.visualOrder("left")
            }
            ModuleGroup {
                id: centerGroup
                anchors.horizontalCenter: parent.horizontalCenter
                y: layout.floating ? topGroup.y + topGroup.implicitHeight + rail.groupGap
                    : Math.min(layout.endY - implicitHeight - rail.groupGap,
                        Math.max(topGroup.y + topGroup.implicitHeight + rail.groupGap, (layout.height - implicitHeight) / 2))
                modules: BarConfig.visualOrder("center")
            }
            ModuleGroup {
                id: endGroup
                anchors.horizontalCenter: parent.horizontalCenter
                y: layout.endY
                modules: BarConfig.visualOrder("right").concat(
                    ScreenshotService.recording ? ["recording"] : [],
                    BarConfig.style === "dynamic" && rail.activities.timerShown ? ["timer"] : [],
                    BarConfig.style === "dynamic" && rail.activities.dndShown ? ["dnd"] : [],
                    BarConfig.style === "dynamic" && rail.activities.devicesShown ? ["devices"] : [],
                    BarConfig.style === "dynamic" && rail.activities.operationShown ? ["operation"] : [],
                    BarConfig.style === "dynamic" && rail.activities.updatesShown ? ["updates"] : [])
            }
        }
    }
}
