pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: rail
    required property var panelWindow
    readonly property var bar: panelWindow?.bar ?? BarConfig
    readonly property var layoutSource: panelWindow?.bar ? panelWindow : BarConfig
    required property var mediaSource
    required property var audioSource
    required property var networkSource
    required property var weatherSource
    required property var clockSource
    required property var activities
    signal actionRequested(string module, bool alternate)
    // Scale the actual margins with the content. The notch owns the outer
    // six pixels, so size cells from its viewport rather than the window.
    readonly property real uiScale: FontConfig.scale
    readonly property real cellWidth: Math.max(1, (dynamic ? sideNotch.width : width)
        - Math.round((rail.bar.style === "full" ? 6 : 10) * uiScale))
    readonly property real tileGap: Math.max(2, Math.round((rail.bar.style === "islands" ? 4 : 2) * uiScale))
    readonly property real tileRadius: Math.round((rail.bar.style === "full" ? 8 : Theme.tileRadius) * uiScale)
    readonly property real groupGap: Math.round(8 * FontConfig.scale)
    readonly property real outerPad: Math.round(6 * FontConfig.scale)
    readonly property bool dynamic: rail.bar.style === "dynamic"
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
    property alias blurClipItem: scroller

    function studioItems() {
        return topGroup.modules.concat(centerGroup.modules, endGroup.modules)
            .map(id => itemFor(id)).filter(item => !!item)
    }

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
        case "microphone": return "󰍬"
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
        case "window": return (panelWindow?.bar ? panelWindow.outputWindow : CompositorService.focusedWindow)?.title || ""
        case "mpris": return mediaSource.trackText || ""
        case "volume": return audioSource.sinkAudio ? Math.round(audioSource.sinkAudio.volume * 100) + "%" : "—"
        case "sysmon": return Math.round(SystemStats.cpuUsage) + "%"
        case "updates": return UpdatesService.lastCheck ? String(UpdatesService.count) : "—"
        case "layout": return CompositorService.layoutLabel
        case "power": return PowerProfileService.available ? PowerProfileService.iconFor(PowerProfileService.current || "balanced") : ""
        case "recording": return I18n.t("Стоп", "Stop")
        case "microphone": return I18n.t("Мик", "Mic")
        case "timer": return activities.timerText
        case "devices": return String(activities.deviceCount)
        case "operation": return activities.operationKind === "capture" ? I18n.t("Запись", "Video") : activities.operationKind === "packages" ? "Pacman" : "Fenestra"
        default: return ""
        }
    }

    // A purpose-built upright status row: a fixed-width icon badge and a
    // right-aligned value. All rows reserve the same space, including 100%,
    // and never decide between stacked and horizontal layout from live text.
    component MetricRow: Item {
        id: metric
        property string glyph: ""
        property string value: ""
        property color tone: Theme.accent
        property bool colored: true
        height: Math.round(18 * rail.uiScale)
        implicitWidth: Math.round(49 * rail.uiScale)
        Rectangle {
            id: badge
            objectName: "sideMetricBadge"
            width: height
            height: parent.height
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            radius: Theme.materialActive || Theme.glassEnabled ? height / 2 : Math.max(3, height * 0.30)
            color: Theme.glassEnabled && metric.colored
                ? Qt.tint(Theme.bg, Theme.glassTint(metric.tone, 0.22))
                : metric.colored ? metric.tone : Theme.chipFill
            Text {
                objectName: "sideMetricIcon"
                // Font fallback (e.g. DejaVu on a fresh install) has
                // different ascent and descent than the selected Nerd Font.
                // Fit it to the badge, rather than centering an unbounded
                // natural-height text item that can spill outside the row.
                anchors.fill: parent
                anchors.margins: Math.max(1, Math.round(rail.uiScale))
                text: metric.glyph
                color: metric.colored ? Theme.readableInk(Theme.glassEnabled ? metric.tone : Theme.accentInk, badge.color)
                    : Theme.barStatusInk(metric.tone)
                font.family: FontConfig.family
                font.pixelSize: Math.round(13 * rail.uiScale)
                fontSizeMode: Text.Fit
                minimumPixelSize: Math.max(1, Math.round(8 * rail.uiScale))
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
        Text {
            objectName: "sideMetricValue"
            anchors.left: badge.right
            anchors.leftMargin: Math.round(2 * rail.uiScale)
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            text: metric.value
            color: Theme.barStatusInk(Theme.fg)
            font.family: FontConfig.family
            font.pixelSize: Math.round(10 * rail.uiScale)
            // Reserve the entire row width and fit wider fallback digits
            // by at most one logical pixel at 100%, without changing the
            // row geometry as a metric moves from 99% to 100%.
            fontSizeMode: Text.Fit
            minimumPixelSize: Math.max(1, Math.round(9 * rail.uiScale))
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
    }

    component StatusTile: GlassSurface {
        id: tile
        property string module: ""
        objectName: "sideTile-" + module
        readonly property string detail: rail.valueFor(module)
        readonly property real uiScale: rail.uiScale
        readonly property bool primaryLabel: module === "clock" || module === "layout"
        readonly property bool title: module === "window" || module === "mpris" || module === "operation"
        readonly property bool paired: module === "volume" || module === "sysmon"
        // Compact continues to use the original meter visuals and click area.
        readonly property bool compactMeter: rail.bar.compact && ["network", "volume", "sysmon"].includes(module)
        readonly property bool singleMetric: ["network", "updates", "power"].includes(module)
        readonly property color statusTone: module === "network" ? rail.networkSource.stateColor
            : module === "volume" && !rail.audioSource.sinkAudio ? Theme.fgMuted
            : module === "volume" && rail.audioSource.sinkAudio?.muted ? Theme.red
            : module === "sysmon" && SystemStats.cpuUsage > 80 ? Theme.red
            : module === "sysmon" && SystemStats.cpuUsage > 50 ? Theme.yellow
            : module === "updates" && !UpdatesService.hasUpdates ? Theme.fgMuted
            : Theme.accent
        readonly property real innerWidth: Math.max(1, width - 2 * Math.round(2 * uiScale))
        readonly property real metricWidth: innerWidth
        readonly property color ink: Theme.barStatusInk(module === "recording" ? Theme.red : Theme.fg)
        readonly property string networkLabel: rail.networkSource.connType === "wifi" ? "WiFi"
            : rail.networkSource.connType === "ethernet" ? "LAN" : "—"
        readonly property string powerLabel: module !== "power" ? "" : !PowerProfileService.available ? "—"
            : PowerProfileService.current === "power-saver" ? I18n.t("Эко", "Eco")
            : PowerProfileService.current === "performance" ? I18n.t("Макс", "Perf")
            : I18n.t("Бал", "Bal")
        readonly property string secondaryMetric: module === "volume"
            ? (rail.audioSource.sourceAudio ? Math.round(rail.audioSource.sourceAudio.volume * 100) + "%" : "—")
            : module === "sysmon" ? Math.round(SystemStats.ramUsage) + "%" : ""
        readonly property string fullDescription: module === "network"
            ? (rail.networkSource.connType === "wifi" ? rail.networkSource.ssid || "Wi-Fi"
               : rail.networkSource.connType === "ethernet" ? "Ethernet" : I18n.offline)
            : module === "volume" ? I18n.t("Звук", "Sound") + ": " + detail + ", "
                + I18n.t("Микрофон", "Microphone") + ": " + secondaryMetric
            : module === "sysmon" ? "CPU " + detail + ", RAM " + secondaryMetric
            : module === "clock" ? detail + ", " + I18n.dateShort(rail.clockSource.date)
                + ", " + rail.weatherSource.weatherText
            : module === "power" ? (PowerProfileService.available
                ? PowerProfileService.labelFor(PowerProfileService.current || "balanced")
                : I18n.t("Профиль недоступен", "Profile unavailable"))
            : detail
        width: rail.cellWidth
        height: implicitHeight
        implicitHeight: Math.max(Math.round(32 * uiScale),
            (compactMeter ? meter.height : tileContent.implicitHeight) + Math.round(8 * uiScale))
        radius: rail.tileRadius
        materialKind: rail.bar.style === "islands" ? "chrome" : "nested"
        base: rail.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
        edge: rail.bar.style === "islands" ? Theme.glassEdge : "transparent"
        borderWidth: rail.bar.style === "islands" ? 1 : 0
        highlight: rail.bar.style === "islands"
        animateColor: false
        activeFocusOnTab: mouse.enabled
        Accessible.role: Accessible.Button
        Accessible.name: BarConfig.moduleMeta[module]?.name || detail || module
        Accessible.description: fullDescription
        Accessible.onPressAction: if (mouse.enabled) rail.actionRequested(module, false)
        Keys.onPressed: event => {
            if (mouse.enabled && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                if (!event.isAutoRepeat) rail.actionRequested(module, false)
                event.accepted = true
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: Math.min(tile.effectiveRadius, width / 2, height / 2)
            color: mouse.pressed ? Theme.chipFill : mouse.containsMouse ? Theme.chipFillHover : "transparent"
            border.width: tile.activeFocus ? 1 : 0
            border.color: Theme.accent
            Behavior on color {
                enabled: Theme.motionEnabled && !Theme.glassEnabled
                ColorAnimation { duration: Theme.motionFeedback }
            }
        }
        Column {
            id: tileContent
            objectName: "sideTileContent"
            visible: !tile.compactMeter
            anchors.centerIn: parent
            width: tile.innerWidth
            spacing: Math.round(3 * tile.uiScale)
            // Time first, then date, then actual weather. A side rail is a
            // vertical information stack, not a squeezed horizontal ticker.
            Text {
                objectName: "sideTime"
                visible: tile.module === "clock"
                width: parent.width
                text: tile.detail
                color: Theme.barStatusInk(Theme.fg)
                font.family: FontConfig.family
                font.pixelSize: Math.round(15 * tile.uiScale)
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
            Text {
                objectName: "sideDate"
                visible: tile.module === "clock"
                width: parent.width
                text: tile.module === "clock" ? Qt.formatDateTime(rail.clockSource.date, "dd.MM") : ""
                color: Theme.barStatusInk(Theme.fgMuted)
                font.family: FontConfig.family
                font.pixelSize: Math.round(10 * tile.uiScale)
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
            MetricRow {
                objectName: "sideWeather"
                visible: tile.module === "clock"
                width: tile.metricWidth
                anchors.horizontalCenter: parent.horizontalCenter
                glyph: tile.module === "clock" ? rail.weatherSource.weatherIcon(rail.weatherSource.condition) : ""
                value: tile.module === "clock" ? (rail.weatherSource.weatherText || "—").replace(/°[CF]$/i, "°") : ""
                tone: Theme.barStatusInk(Theme.yellow)
                colored: false
            }
            LayoutModule {
                visible: tile.module === "layout"
                compact: true
                width: Math.min(implicitWidth, tile.innerWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                hovered: mouse.containsMouse
                pressed: mouse.pressed
            }
            MetricRow {
                objectName: "sideMainMetric"
                visible: tile.paired || tile.singleMetric
                width: tile.metricWidth
                anchors.horizontalCenter: parent.horizontalCenter
                glyph: rail.iconFor(tile.module)
                value: tile.module === "network" ? tile.networkLabel
                    : tile.module === "power" ? tile.powerLabel : tile.detail
                tone: tile.statusTone
            }
            MetricRow {
                objectName: "sideSecondaryMetric"
                visible: tile.paired
                width: tile.metricWidth
                anchors.horizontalCenter: parent.horizontalCenter
                glyph: tile.module === "volume"
                    ? (rail.audioSource.sourceAudio?.muted ? "󰍭" : "󰍬") : "󰘚"
                value: tile.secondaryMetric
                tone: tile.module === "volume"
                    ? (!rail.audioSource.sourceAudio ? Theme.fgMuted : rail.audioSource.sourceAudio.muted ? Theme.red : Theme.green)
                    : tile.module === "sysmon" ? (SystemStats.ramUsage > 80 ? Theme.red
                        : SystemStats.ramUsage > 50 ? Theme.yellow : Theme.accent2) : Theme.fgMuted
            }
            Text {
                objectName: "sideGlyph"
                visible: !tile.primaryLabel && !tile.paired && !tile.singleMetric
                width: parent.width
                text: rail.iconFor(tile.module)
                color: tile.ink
                font.family: FontConfig.family
                font.pixelSize: Math.round(17 * tile.uiScale)
                horizontalAlignment: Text.AlignHCenter
            }
            Text {
                objectName: "sideTitle"
                visible: !tile.primaryLabel && !tile.paired && !tile.singleMetric
                    && (tile.title || tile.detail !== "")
                width: parent.width
                text: tile.detail || (tile.module === "window" ? I18n.t("Стол", "Desk") : "—")
                textFormat: Text.PlainText
                // Long titles are informational only; their entire string
                // stays available to accessibility and in the connected popup.
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                color: Theme.barStatusInk(Theme.fgMuted)
                font.family: FontConfig.family
                font.pixelSize: Math.round(10 * tile.uiScale)
            }
        }
        Loader {
            id: meter
            objectName: "sideCompactMeter"
            active: tile.compactMeter
            visible: active
            anchors.centerIn: parent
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
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => rail.actionRequested(tile.module, m.button === Qt.RightButton)
            onWheel: wheel => {
                const sink = rail.audioSource?.sinkAudio
                if (tile.module !== "volume" || !sink || scroller.interactive || !wheel.angleDelta.y) {
                    wheel.accepted = false
                    return
                }
                sink.volume = Math.min(1, Math.max(0, sink.volume + Math.sign(wheel.angleDelta.y) * 0.05))
                rail.audioSource.showSinkOsd()
            }
        }
    }

    component WorkspacesTile: GlassSurface {
        id: tile
        property string module: "workspaces"
        width: rail.cellWidth
        height: implicitHeight
        implicitHeight: workspaceRepeater.count > 0 ? list.implicitHeight + Math.round(8 * FontConfig.scale)
            : Math.round(34 * FontConfig.scale)
        radius: rail.tileRadius
        materialKind: rail.bar.style === "islands" ? "chrome" : "nested"
        base: rail.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
        edge: rail.bar.style === "islands" ? Theme.glassEdge : "transparent"
        borderWidth: rail.bar.style === "islands" ? 1 : 0
        highlight: rail.bar.style === "islands"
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
            edge: rail.layoutSource.effectivePosition
            variant: rail.bar.workspaceStyle
        }
        Column {
            id: list
            anchors.centerIn: parent
            spacing: Math.round(4 * FontConfig.scale)
            Repeater {
                id: workspaceRepeater
                model: rail.panelWindow?.workspaces ?? CompositorService.allWorkspaces.filter(
                    w => !rail.panelWindow.screen?.name || w.output === rail.panelWindow.screen.name)
                delegate: WorkspaceIndicator {
                    required property var modelData
                    anchors.horizontalCenter: list.horizontalCenter
                    railWidth: tile.width - Math.round(8 * FontConfig.scale)
                    workspaceIndex: modelData.idx
                    workspaceKey: String(modelData.id)
                    outputName: modelData.output || ""
                    flow: sideWorkspaceFlow
                    edge: sideWorkspaceFlow.edge
                    variant: sideWorkspaceFlow.variant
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
        id: tray
        property string module: "tray"
        width: rail.cellWidth
        implicitHeight: icons.implicitHeight > 0 ? icons.implicitHeight + Math.round(8 * rail.uiScale) : 0
        height: implicitHeight
        visible: implicitHeight > 0
        radius: rail.tileRadius
        materialKind: rail.bar.style === "islands" ? "chrome" : "nested"
        base: rail.bar.style === "islands" ? Theme.barSurfaceTint(Theme.glassIsland) : "transparent"
        edge: rail.bar.style === "islands" ? Theme.glassEdge : "transparent"
        borderWidth: rail.bar.style === "islands" ? 1 : 0
        highlight: rail.bar.style === "islands"
        animateColor: false
        TrayModule {
            id: icons
            anchors.centerIn: parent
            vertical: true
            availableWidth: Math.max(1, tray.width - Math.round(6 * rail.uiScale))
            panelWindow: rail.panelWindow
        }
    }

    component ModuleGroup: Column {
        id: group
        property var modules: []
        // Profile snapshots are immutable. Rebuild delegates only when
        // this rail's module ids change, preserving focused popup anchors.
        readonly property string order: modules.join(",")
        width: rail.cellWidth
        spacing: rail.tileGap
        function itemFor(id) {
            for (let i = 0; i < slots.count; i++) {
                const slot = slots.itemAt(i)
                if (slot?.modelData === id) return slot.item
            }
            return null
        }
        Repeater {
            id: slots
            model: group.order ? group.order.split(",") : []
            delegate: Loader {
                id: slot
                required property string modelData
                width: group.width
                height: item ? item.implicitHeight : 0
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
        attachedEdge: rail.layoutSource.effectivePosition
        readonly property real endInset: notchFlare + 6
        width: Math.max(1, rail.width - 6)
        height: Math.min(rail.height, rail.balancedHeight + 2 * endInset)
        x: attachedEdge === "right" ? rail.width - width * rail.reveal : -width * (1 - rail.reveal)
        y: (rail.height - height) / 2
        visible: rail.dynamic && rail.groupHeights > 0
    }
    // A solid/monolithic bar is fixed to the output, even while the
    // crowded content scrolls. Its rounded ends and blur never scroll away.
    GlassSurface {
        id: railBackground
        x: rail.bar.style === "full" ? 0 : Math.round(3 * rail.uiScale)
        width: parent.width - 2 * x
        y: rail.bar.style === "full" ? 0 : Math.round(3 * rail.uiScale)
        height: parent.height - 2 * y
        radius: rail.bar.style === "full" ? 0 : Math.round(20 * rail.uiScale)
        materialKind: "chrome"
        visible: !rail.dynamic && rail.bar.style !== "islands"
        base: Theme.barSurfaceTint(Theme.glassPanel)
        edge: Theme.glassBorder
        borderWidth: rail.bar.style === "full" ? 0 : 1
        highlight: rail.bar.style !== "full"
        animateColor: false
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
            ModuleGroup {
                id: topGroup
                anchors.horizontalCenter: parent.horizontalCenter
                y: layout.startY
                modules: rail.layoutSource.visibleOrder("left")
            }
            ModuleGroup {
                id: centerGroup
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(Math.max(layout.startY + rail.startHeight + (rail.startHeight > 0 ? rail.groupGap : 0),
                    Math.min((layout.height - implicitHeight) / 2,
                             layout.endY - implicitHeight - (rail.endHeight > 0 ? rail.groupGap : 0))))
                modules: rail.layoutSource.visibleOrder("center")
            }
            ModuleGroup {
                id: endGroup
                anchors.horizontalCenter: parent.horizontalCenter
                y: layout.endY
                // The editor orders vertical groups top-to-bottom. Mirroring
                // the horizontal right anchor here used to invert its ↑/↓ buttons.
                modules: rail.layoutSource.visibleOrder("right").concat(
                    !rail.panelWindow?.detachedIsland && ScreenshotService.recording ? ["recording"] : [],
                    rail.activities.microphoneShown ? ["microphone"] : [],
                    rail.dynamic && rail.activities.timerShown ? ["timer"] : [],
                    rail.dynamic && rail.activities.dndShown ? ["dnd"] : [],
                    rail.dynamic && rail.activities.devicesShown ? ["devices"] : [],
                    rail.dynamic && rail.activities.operationShown ? ["operation"] : [],
                    rail.dynamic && rail.activities.updatesShown ? ["updates"] : [])
            }
        }
    }
    Rectangle {
        objectName: "sideScrollThumb"
        readonly property real maxOffset: Math.max(1, scroller.contentHeight - scroller.height)
        visible: scroller.interactive && scroller.height > 0
        enabled: false
        width: Math.max(2, Math.round(2 * rail.uiScale))
        height: Math.min(scroller.height, Math.max(Math.round(18 * rail.uiScale),
                    scroller.height * scroller.height / Math.max(1, scroller.contentHeight)))
        x: rail.layoutSource.effectivePosition === "left" ? scroller.x + 1
            : scroller.x + scroller.width - width - 1
        y: scroller.y + Math.max(0, Math.min(1, scroller.contentY / maxOffset)) * (scroller.height - height)
        radius: width / 2
        color: Theme.barStatusInk(Theme.fgMuted)
        opacity: 0.65
    }
}
