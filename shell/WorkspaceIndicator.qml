pragma ComponentBehavior: Bound
import QtQuick

// A stable input cell around each indicator. Markers change shape, never the ID
// targeted by a click. This component needs no polling or compositor connection.
Item {
    id: cell
    required property int workspaceIndex
    required property bool current
    required property bool occupied
    required property bool urgent
    property string workspaceName: ""
    property string workspaceKey: String(workspaceIndex)
    property string outputName: ""
    property WorkspaceFlow flow: null
    readonly property bool sharedActive: !!flow && current && flow.hasTarget && (flow.targetKey === workspaceKey || flow.targetOutput === outputName)
    readonly property bool selectedInk: flow ? (current && !sharedActive || flow.covers(cell)) : current
    readonly property color markerInk: flow && flow.covers(cell) ? Theme.readableInk(Theme.accentInk, flow.selectionColor) : activeInk
    property string variant: BarConfig.workspaceStyle
    property string edge: BarConfig.effectivePosition
    property bool interactive: true
    property real railWidth: 42
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property bool beads: variant === "beads"
    readonly property bool tabs: variant === "tabs"
    readonly property bool pills: !beads && !tabs
    readonly property color stateColor: urgent ? Theme.red : Theme.accent
    readonly property real uiScale: FontConfig.scale
    readonly property int numberSize: Math.round((vertical ? 11 : flow ? 12 : current ? 13 : 12) * uiScale)
    readonly property color activeInk: Theme.readableInk(Theme.accentInk, stateColor)
    signal activated()

    implicitWidth: vertical ? Math.max(12, Math.min(railWidth, Math.round(36 * uiScale)))
        : beads ? Math.round((flow ? 22 : current ? 30 : 22) * uiScale)
        : Math.max(!flow && current && pills ? 36 : 26, Math.ceil(flow ? stableMetrics.advanceWidth : numMetrics.advanceWidth) + 2)
    implicitHeight: vertical ? Math.round((beads ? 22 : 26) * uiScale) : 26
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: interactive
    Accessible.role: Accessible.Button
    Accessible.ignored: !interactive
    Accessible.name: I18n.t("Рабочий стол ", "Workspace ") + workspaceIndex + (workspaceName ? ": " + workspaceName : "")
    Accessible.description: [current ? I18n.t("Активный", "Active") : "", urgent ? I18n.t("Требует внимания", "Urgent") : "",
        occupied ? I18n.t("Есть окна", "Occupied") : I18n.t("Пустой", "Empty")].filter(Boolean).join(", ")
    Accessible.onPressAction: if (interactive) activated()
    Keys.onPressed: event => {
        if (interactive && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)) {
            if (!event.isAutoRepeat) activated()
            event.accepted = true
        }
    }

    TextMetrics {
        id: numMetrics
        text: String(cell.workspaceIndex)
        font.family: FontConfig.family
        font.pixelSize: cell.numberSize
        font.bold: cell.current
    }
    TextMetrics { id: stableMetrics; text: numMetrics.text; font.family: FontConfig.family; font.pixelSize: cell.numberSize; font.bold: true }
    onCurrentChanged: if (flow) flow.schedule()
    onWidthChanged: if (flow) flow.schedule()
    onHeightChanged: if (flow) flow.schedule()
    Behavior on implicitWidth { enabled: Theme.motionEnabled && cell.interactive && !cell.flow; NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }

    Rectangle {
        parent: cell.flow ? cell.flow.backgroundLayer : cell
        x: cell.flow ? cell.x : 0
        y: cell.flow ? cell.y : 0
        width: cell.width; height: cell.height
        visible: cell.visible
        radius: cell.pills ? height / 2 : 5
        color: cell.pills && cell.current && !cell.sharedActive ? cell.stateColor
            : hit.pressed && Theme.materialActive ? Theme.primaryContainer
            : hit.containsMouse ? Theme.chipFillHover : cell.pills ? Theme.chipFill : "transparent"
        Behavior on color {
            enabled: Theme.materialMotion && cell.interactive
            ColorAnimation { duration: Theme.motionFeedback }
        }
    }
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        radius: cell.pills ? height / 2 : 5
        border.width: cell.activeFocus || (cell.pills && cell.urgent) ? 2 : 0
        border.color: cell.activeFocus ? (cell.pills && cell.selectedInk ? cell.markerInk : Theme.accent) : Theme.red
    }

    // Beads: an elongated selection, a solid occupied bead, a hollow vacant bead.
    Rectangle {
        id: bead
        visible: cell.beads && !cell.sharedActive
        anchors.centerIn: parent
        readonly property real diameter: Math.round(8 * cell.uiScale)
        readonly property real length: Math.min(cell.vertical ? cell.height - 4 : cell.width - 4, Math.round(22 * cell.uiScale))
        Behavior on width {
            enabled: Theme.materialMotion && cell.interactive && !cell.flow
            NumberAnimation { duration: Theme.materialFast; easing.type: Easing.OutCubic }
        }
        Behavior on height {
            enabled: Theme.materialMotion && cell.interactive && !cell.flow
            NumberAnimation { duration: Theme.materialFast; easing.type: Easing.OutCubic }
        }
        width: cell.current && !cell.vertical ? length : diameter
        height: cell.current && cell.vertical ? length : diameter
        radius: Math.min(width, height) / 2
        color: cell.current || cell.urgent ? cell.stateColor : cell.occupied ? Theme.fg : "transparent"
        border.width: cell.current || cell.urgent || cell.occupied ? 0 : 1
        border.color: Theme.fgMuted
        Rectangle {
            anchors.centerIn: parent
            visible: cell.current && cell.occupied
            width: 3; height: 3; radius: 2; color: cell.activeInk
        }
    }

    Rectangle {
        anchors.centerIn: parent
        visible: cell.beads && cell.sharedActive && cell.occupied && !cell.flow.moving
        width: 3; height: 3; radius: 2; color: cell.activeInk
    }
    Text {
        visible: !cell.beads
        anchors.centerIn: parent
        anchors.verticalCenterOffset: cell.pills && cell.occupied ? -2 : 0
        width: parent.width - 2
        text: numMetrics.text
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        font: numMetrics.font
        color: cell.pills && cell.selectedInk ? cell.markerInk : cell.urgent ? Theme.red : Theme.fg
    }
    Rectangle {
        visible: cell.pills && cell.occupied
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: cell.vertical ? 2 : 3
        width: cell.vertical ? 3 : 4; height: width; radius: width / 2
        color: cell.selectedInk ? cell.markerInk : cell.stateColor
    }

    // Tabs: the accent faces the desk, like a page tab on the screen edge.
    // Occupied but inactive workspaces retain a short centered notch.
    Rectangle {
        visible: cell.tabs && !cell.sharedActive && (cell.current || cell.urgent || cell.occupied)
        readonly property real longSide: cell.vertical ? cell.height : cell.width
        readonly property real span: Math.min(longSide - 4, (cell.current || cell.urgent ? 21 : 6) * cell.uiScale)
        width: cell.vertical ? 3 : span
        height: cell.vertical ? span : 3
        x: cell.vertical ? (cell.edge === "left" ? cell.width - width : 0) : (cell.width - width) / 2
        y: cell.vertical ? (cell.height - height) / 2 : (cell.edge === "top" ? cell.height - height : 0)
        radius: 1.5
        color: cell.current || cell.urgent ? cell.stateColor : Theme.fgMuted
    }
    MouseArea {
        id: hit
        anchors.fill: parent
        enabled: cell.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: cell.activated()
    }
}
