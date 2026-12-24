pragma ComponentBehavior: Bound
import QtQuick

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
    readonly property real groupGap: Math.round(8 * FontConfig.scale)
    readonly property real outerPad: Math.round(6 * FontConfig.scale)
    readonly property bool dynamic: BarConfig.style === "dynamic"
    readonly property real startHeight: topGroup.implicitHeight
    readonly property real middleHeight: centerGroup.implicitHeight
    readonly property real endHeight: endGroup.implicitHeight
    readonly property real groupHeights: startHeight + middleHeight + endHeight
    readonly property int groupCount: (startHeight > 0) + (middleHeight > 0) + (endHeight > 0)
    readonly property real groupsHeight: groupHeights + Math.max(0, groupCount - 1) * groupGap
    // Like the horizontal island: reserve equal space to either side of the
    // middle group if it fits. On short screens let it move only enough to
    // avoid a collision; scroll only when even the packed groups cannot fit.
    readonly property real balancedHeight: middleHeight > 0
        ? middleHeight + 2 * Math.max(startHeight > 0 ? startHeight + groupGap : 0,
                                     endHeight > 0 ? endHeight + groupGap : 0)
        : groupsHeight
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
        case "volume": return !audioSource.sinkAudio ? "󰕾" : audioSource.sinkAudio.muted ? "󰝟"
            : audioSource.sinkAudio.volume < 0.3 ? "󰕿" : audioSource.sinkAudio.volume < 0.7 ? "󰖀" : "󰕾"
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
        readonly property real uiScale: FontConfig.scale
        readonly property bool primaryLabel: module === "clock" || (module === "layout" && detail !== "" && detail !== "—")
        readonly property bool title: module === "window" || module === "mpris" || module === "operation"
        // The same three meters participate in Compact on a horizontal bar.
        readonly property bool compactMeter: BarConfig.compact && ["network", "volume", "sysmon"].includes(module)
        readonly property bool statusChip: ["volume", "sysmon", "network", "updates", "power"].includes(module)
        readonly property color statusTone: module === "network" ? rail.networkSource.stateColor
            : module === "volume" && !rail.audioSource.sinkAudio ? Theme.fgMuted
            : module === "volume" && rail.audioSource.sinkAudio?.muted ? Theme.red
            : module === "sysmon" && SystemStats.cpuUsage > 80 ? Theme.red
            : module === "sysmon" && SystemStats.cpuUsage > 50 ? Theme.yellow
            : module === "updates" && !UpdatesService.hasUpdates ? Theme.fgMuted : Theme.accent
        readonly property real innerWidth: Math.max(1, width - 2 * Math.round(4 * uiScale))
        readonly property bool stacked: !primaryLabel && detail !== "" && (title
            || (statusChip ? railBadge.implicitWidth : glyph.implicitWidth) + row.spacing + measure.advanceWidth > innerWidth)
        readonly property color ink: module === "recording" ? Theme.red
            : module === "network" ? rail.networkSource.stateColor : Theme.fg
        width: rail.cellWidth
        height: implicitHeight
        implicitHeight: Math.max(Math.round(34 * uiScale), (compactMeter ? meter.height : tileContent.implicitHeight) + Math.round(8 * uiScale))
        radius: BarConfig.style === "full" ? 8 : 13
        base: mouse.containsMouse ? Theme.chipFillHover : BarConfig.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
        edge: BarConfig.style === "islands" ? Theme.glassEdge : "transparent"
        borderWidth: BarConfig.style === "islands" ? 1 : 0
        highlight: BarConfig.style === "islands"
        animateColor: false
        Accessible.role: Accessible.Button
        Accessible.name: BarConfig.moduleMeta[module]?.name || detail || module
        Accessible.description: module === "network"
            ? (rail.networkSource.connType === "wifi" ? rail.networkSource.ssid || "Wi-Fi"
               : rail.networkSource.connType === "ethernet" ? "Ethernet" : I18n.offline)
            : detail
        Accessible.onPressAction: if (mouse.enabled) rail.actionRequested(module, false)
        TextMetrics {
            id: measure
            text: tile.detail
            font: shortValue.font
        }
        Column {
            id: tileContent
            visible: !tile.compactMeter
            anchors.centerIn: parent
            width: tile.innerWidth
            spacing: Math.round(2 * tile.uiScale)
            LayoutModule {
                visible: tile.module === "layout"
                compact: true
                width: Math.min(implicitWidth, tile.innerWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                hovered: mouse.containsMouse
                pressed: mouse.pressed
            }
            Row {
                id: row
                visible: tile.module !== "layout"
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Math.round(3 * tile.uiScale)
                Text {
                    id: glyph
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !tile.primaryLabel && !tile.statusChip
                    text: rail.iconFor(tile.module)
                    color: tile.ink
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(15 * tile.uiScale)
                }
                BarStatusChip {
                    id: railBadge
                    visible: tile.statusChip
                    anchors.verticalCenter: parent.verticalCenter
                    icon: rail.iconFor(tile.module)
                    tone: tile.statusTone
                    hovered: mouse.containsMouse
                    pressed: mouse.pressed
                }
                Text {
                    id: shortValue
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !tile.stacked && tile.detail !== ""
                    width: Math.min(implicitWidth, tile.innerWidth)
                    text: tile.detail
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((tile.module === "clock" ? 13 : 11) * tile.uiScale)
                    font.weight: tile.primaryLabel ? Font.DemiBold : Font.Normal
                }
            }
            Text {
                visible: tile.module !== "layout" && tile.stacked
                width: parent.width
                text: tile.detail
                textFormat: Text.PlainText
                // A short rail cannot wrap a long window or track name usefully.
                // Keep one upright line; the full string remains accessible.
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                color: Theme.fgMuted
                font.family: FontConfig.family
                font.pixelSize: Math.round(10 * tile.uiScale)
            }
        }
        Loader {
            id: meter
            active: tile.compactMeter
            visible: active
            anchors.centerIn: parent
            // The MouseArea below owns the full cell, also on right-click.
            enabled: false
            sourceComponent: MiniRing {
                size: Math.round(26 * tile.uiScale)
                icon: rail.iconFor(tile.module)
                value: tile.module === "network" ? (rail.networkSource.connType === "ethernet" ? 1
                    : rail.networkSource.connType === "wifi" ? Math.max(0, rail.networkSource.signal) / 100 : 0)
                    : tile.module === "sysmon" ? SystemStats.cpuUsage / 100 : rail.audioSource.sinkAudio?.volume ?? 0
                value2: tile.module === "sysmon" ? SystemStats.ramUsage / 100
                    : tile.module === "volume" ? (rail.audioSource.sourceAudio?.volume ?? -1) : -1
                color: tile.module === "network" ? rail.networkSource.stateColor
                    : tile.module === "volume" && rail.audioSource.sinkAudio?.muted ? Theme.red
                    : tile.module === "sysmon" && SystemStats.cpuUsage > 80 ? Theme.red
                    : tile.module === "sysmon" && SystemStats.cpuUsage > 50 ? Theme.yellow : Theme.accent
                color2: tile.module === "volume" ? (rail.audioSource.sourceAudio?.muted ? Theme.red : Theme.green)
                    : SystemStats.ramUsage > 80 ? Theme.red : SystemStats.ramUsage > 50 ? Theme.yellow : Theme.accent2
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
        implicitHeight: workspaceRepeater.count > 0 ? list.implicitHeight + Math.round(8 * FontConfig.scale)
            : Math.round(34 * FontConfig.scale)
        radius: 13
        base: BarConfig.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
        edge: BarConfig.style === "islands" ? Theme.glassEdge : "transparent"
        borderWidth: BarConfig.style === "islands" ? 1 : 0
        highlight: BarConfig.style === "islands"
        animateColor: false
        Text {
            anchors.centerIn: parent
            visible: workspaceRepeater.count === 0
            text: "—"
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round(12 * FontConfig.scale)
            Accessible.name: I18n.t("Нет рабочих столов на этом экране", "No workspaces on this output")
        }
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
        base: BarConfig.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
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
                height: item && (modelData !== "tray" || item.implicitHeight > 12) ? item.implicitHeight : 0
                visible: height > 0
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
        height: Math.min(rail.height, rail.balancedHeight + 2 * endInset)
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
        contentHeight: Math.max(height, rail.groupsHeight + (rail.dynamic ? 0 : 2 * rail.outerPad))
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height + 0.5
        boundsBehavior: Flickable.StopAtBounds

        Item {
            id: layout
            width: scroller.width
            height: scroller.contentHeight
            readonly property real inset: rail.dynamic ? 0 : rail.outerPad
            readonly property real startY: inset
            readonly property real endY: height - rail.endHeight - inset
            GlassSurface {
                id: railBackground
                x: BarConfig.style === "full" ? 0 : 4
                width: parent.width - 2 * x
                y: BarConfig.style === "full" ? 0 : 3
                height: parent.height - 2 * y
                radius: BarConfig.style === "full" ? 0 : 20
                visible: !rail.dynamic && BarConfig.style !== "islands"
                base: Theme.barSurfaceTint(Theme.glassPanel)
                edge: Theme.glassBorder
                borderWidth: BarConfig.style === "full" ? 0 : 1
                highlight: BarConfig.style !== "full"
                animateColor: false
            }
            ModuleGroup {
                id: topGroup
                anchors.horizontalCenter: parent.horizontalCenter
                y: layout.startY
                modules: BarConfig.visibleOrder("left")
            }
            ModuleGroup {
                id: centerGroup
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(Math.max(layout.startY + rail.startHeight + (rail.startHeight > 0 ? rail.groupGap : 0),
                    Math.min((layout.height - implicitHeight) / 2,
                             layout.endY - implicitHeight - (rail.endHeight > 0 ? rail.groupGap : 0))))
                modules: BarConfig.visibleOrder("center")
            }
            ModuleGroup {
                id: endGroup
                anchors.horizontalCenter: parent.horizontalCenter
                y: layout.endY
                // The editor orders vertical groups top-to-bottom. Mirroring
                // the horizontal right anchor here used to invert its ↑/↓ buttons.
                modules: BarConfig.visibleOrder("right").concat(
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
