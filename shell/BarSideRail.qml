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
    readonly property bool dynamic: BarConfig.style === "dynamic"
    readonly property real groupHeights: topGroup.implicitHeight + centerGroup.implicitHeight + endGroup.implicitHeight
    readonly property real groupsHeight: groupHeights + 2 * groupGap
    readonly property real packedHeight: groupsHeight + 12
    property alias notchItem: sideNotch
    property bool entered: false
    Component.onCompleted: Qt.callLater(() => { rail.entered = true })
    property real reveal: dynamic && entered ? 1 : 0
    Behavior on reveal {
        enabled: Theme.motionEnabled
        NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic }
    }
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
        case "window": return CompositorService.focusedWindow?.title || ""
        case "mpris": return mediaSource.trackText || ""
        case "volume": return audioSource.sinkAudio ? Math.round(audioSource.sinkAudio.volume * 100) + "%" : "—"
        case "sysmon": return Math.round(SystemStats.cpuUsage) + "%"
        case "updates": return UpdatesService.lastCheck ? String(UpdatesService.count) : "—"
        case "layout": return CompositorService.layoutLabel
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
            enabled: tile.module !== "layout" || CompositorService.streamConnected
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
        WorkspaceFlow {
            id: sideWorkspaceFlow
            anchors.fill: list
            source: workspaceRepeater
            positioner: list
            screenName: rail.panelWindow.screen?.name ?? ""
        }
        Column {
            id: list
            anchors.centerIn: parent
            spacing: 4
            Repeater {
                id: workspaceRepeater
                model: CompositorService.allWorkspaces.filter(w => !rail.panelWindow.screen?.name || w.output === rail.panelWindow.screen.name)
                delegate: WorkspaceIndicator {
                    required property var modelData
                    anchors.horizontalCenter: list.horizontalCenter
                    railWidth: tile.width - 8
                    workspaceIndex: modelData.idx
                    workspaceKey: String(modelData.id)
                    outputName: modelData.output || ""
                    flow: sideWorkspaceFlow
                    workspaceName: modelData.name || ""
                    current: modelData.is_active === true
                    occupied: CompositorService.workspaceOccupied(modelData.id)
                    urgent: modelData.is_urgent === true
                    onActivated: CompositorService.focusWorkspaceById(modelData.id)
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

    // Keep the painted notch stationary when a crowded rail is scrolled.
    // The viewport excludes both concave caps; no text/hit area is rotated.
    EdgeNotchSurface {
        id: sideNotch
        attachedEdge: BarConfig.effectivePosition
        readonly property real endInset: notchFlare + 6
        width: Math.max(1, rail.width - 6)
        height: Math.min(rail.height, rail.groupsHeight + 2 * endInset)
        x: attachedEdge === "right" ? rail.width - width * rail.reveal : -width * (1 - rail.reveal)
        y: (rail.height - height) / 2
        visible: rail.dynamic && rail.groupHeights > 0
    }
    Flickable {
        id: scroller
        x: rail.dynamic ? sideNotch.x : 0
        y: rail.dynamic ? sideNotch.y + sideNotch.endInset : 0
        width: rail.dynamic ? sideNotch.width : rail.width
        height: rail.dynamic ? Math.max(0, sideNotch.height - 2 * sideNotch.endInset) : rail.height
        clip: true
        contentWidth: width
        contentHeight: Math.max(height, rail.dynamic ? rail.groupsHeight : rail.packedHeight)
        boundsBehavior: Flickable.StopAtBounds

        Item {
            id: layout
            width: scroller.width
            height: scroller.contentHeight
            readonly property bool floating: rail.dynamic
            readonly property real startY: floating ? 0 : 6
            readonly property real endY: floating ? centerGroup.y + centerGroup.implicitHeight + rail.groupGap
                : height - endGroup.implicitHeight - 6
            GlassSurface {
                id: railBackground
                x: BarConfig.style === "full" ? 0 : 4
                width: parent.width - 2 * x
                y: BarConfig.style === "full" ? 0 : 3
                height: parent.height - 2 * y
                radius: BarConfig.style === "full" ? 0 : 20
                visible: !rail.dynamic && BarConfig.style !== "islands"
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
