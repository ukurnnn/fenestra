pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// A detached island owns only its painted notch. Keep the activity service
// and clock shared with inline islands, even across hotplug and edge changes.
PanelWindow {
    id: panel
    required property var output
    screen: output
    required property var clockSource
    signal openPageRequested(string page)
    readonly property var settings: MonitorLayouts.settings(output, "island")
    readonly property bool shown: !!output && settings.enabled && Quickshell.screens.includes(output)
    readonly property string edge: settings.position
    readonly property string effectivePosition: edge
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property int thickness: MonitorLayouts.islandThickness(output)
    readonly property string barEdge: MonitorLayouts.edge(output, "bar")
    readonly property int barSize: MonitorLayouts.inset(output)
    readonly property int inset: edge === barEdge ? barSize : 0
    readonly property int panelThickness: inset + thickness
    readonly property int start: barEdge === (vertical ? "top" : "left") ? barSize : 0
    readonly property int end: barEdge === (vertical ? "bottom" : "right") ? barSize : 0
    readonly property int available: Math.max(1, (vertical ? height : width) - start - end)
    readonly property int pad: 16
    readonly property int length: Math.min(available, 2 * pad + (chips.visible
        ? (vertical ? chips.implicitHeight : chips.implicitWidth) : (vertical ? 42 : idle.implicitWidth + 16)))
    readonly property int offset: start + Math.round((available - length) / 2)
    readonly property rect bounds: Qt.rect(
        notch.x + (edge === "right" ? (output?.width ?? width) - width : 0),
        notch.y + (edge === "bottom" ? (output?.height ?? height) - height : 0),
        notch.width, notch.height)

    visible: shown
    implicitWidth: vertical ? panelThickness : 0
    implicitHeight: vertical ? 0 : panelThickness
    anchors {
        top: panel.edge !== "bottom"
        bottom: panel.edge !== "top"
        left: panel.edge !== "right"
        right: panel.edge !== "left"
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "quickshell-island"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {
        id: shape
        Region { item: notch.blurBody; radius: notch.radius }
        Region { item: notch.blurBridge }
    }
    BackgroundEffect.blurRegion: Theme.glassEnabled && Theme.glassBlur ? shape : null

    EdgeNotchSurface {
        id: notch
        attachedEdge: panel.edge
        x: !panel.vertical ? panel.offset : panel.edge === "left" ? panel.inset : 0
        y: panel.vertical ? panel.offset : panel.edge === "top" ? panel.inset : 0
        width: panel.vertical ? panel.thickness : panel.length
        height: panel.vertical ? panel.length : panel.thickness

        // Keep every activity reachable on narrow portrait outputs.
        Flickable {
            id: viewport
            anchors.centerIn: parent
            width: panel.vertical ? parent.width : Math.max(1, parent.width - 2 * panel.pad)
            height: panel.vertical ? Math.max(1, parent.height - 2 * panel.pad) : parent.height
            contentWidth: Math.max(width, chips.implicitWidth)
            contentHeight: Math.max(height, chips.implicitHeight)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            DynamicActivities {
                id: chips
                anchors.centerIn: parent
                active: panel.shown
                verticalRail: panel.vertical
                compact: panel.settings.compact || panel.vertical
                stackWidth: panel.vertical ? Math.max(1, panel.thickness - 8) : 0
                updatesModuleShown: false
                onOpenPageRequested: page => panel.openPageRequested(page)
                onStopRecordingRequested: ScreenshotService.stopRecording()
            }
        }

        Text {
            id: idle
            visible: !chips.visible
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            text: visible && panel.shown ? Qt.formatDateTime(panel.clockSource.date, panel.vertical ? "HH\nmm" : "HH:mm") : ""
            font.family: FontConfig.family
            font.pixelSize: Math.min(18, Math.round((panel.settings.compact ? 12 : 14) * FontConfig.scale))
            font.bold: true
            color: Theme.barStatusInk(Theme.fg)
        }
        MouseArea {
            anchors.fill: parent
            enabled: idle.visible
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.Button
            Accessible.name: I18n.t("Студия раскладки", "Layout Studio")
            Accessible.onPressAction: panel.openPageRequested("layoutstudio")
            onClicked: panel.openPageRequested("layoutstudio")
        }
    }
}
