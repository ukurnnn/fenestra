pragma ComponentBehavior: Bound
import QtQuick

// One continuous selection surface, independent of the Niri repeater's lifetime.
// This also keeps the hit cells stable while their selected state changes.
Item {
    id: flow
    required property Repeater source
    required property Item positioner
    property string screenName: ""
    property string edge: BarConfig.effectivePosition
    property string variant: BarConfig.workspaceStyle
    readonly property bool vertical: edge === "left" || edge === "right"
    property alias backgroundLayer: chipLayer
    readonly property var sourceModel: source.model
    property string targetKey: ""
    property string targetOutput: ""
    property bool hasTarget: false
    property real targetStart: 0
    property real targetEnd: 0
    property real actualStart: 0
    property real actualEnd: 0
    property real crossStart: 0
    property real crossSize: 0
    property color selectionColor: Theme.accent
    readonly property real maxStretch: Theme.materialMotion ? Math.min(1.65, 1 + 0.5 * (Theme.motionIntensity ?? 1)) : 1.65
    readonly property real stretch: Math.min(Math.max(1, actualEnd - actualStart), Math.max(1, (targetEnd - targetStart) * maxStretch))
    readonly property real axisStart: (actualStart + actualEnd - stretch) / 2
    readonly property bool moving: travel.running
    property bool initialized: false

    function covers(cell) {
        if (!hasTarget || variant !== "pills") return false
        const center = vertical ? cell.y + cell.height / 2 : cell.x + cell.width / 2
        return center >= axisStart && center <= axisStart + stretch
    }

    function refresh(snap) {
        if (!source || !visible) return
        let chosen = null
        let screenActive = null
        let lastEnd = -1
        for (let i = 0; i < source.count; ++i) {
            const item = source.itemAt(i)
            if (!item) return
            const start = vertical ? item.y : item.x
            const length = vertical ? item.height : item.width
            // Repeater rebuilds on Niri events before its positioner polishes.
            // A new cell can briefly be at zero, even if it is the last one.
            // Keep the presented marker until the real non-overlapping layout.
            if (length <= 0 || start < lastEnd - 0.5) return
            lastEnd = start + length
            if (!item.current) continue
            if (!chosen) chosen = item
            if (screenName && item.outputName === screenName) screenActive = item
        }
        chosen = screenActive || chosen
        if (!chosen) {
            travel.stop()
            hasTarget = false
            initialized = false
            targetKey = ""
            targetOutput = ""
            return
        }
        if (chosen.width <= 0 || chosen.height <= 0) return
        let x = chosen.x, y = chosen.y, w = chosen.width, h = chosen.height
        if (variant === "beads") {
            const diameter = Math.round(8 * chosen.uiScale)
            const length = Math.min((vertical ? h : w) - 4, Math.round(22 * chosen.uiScale))
            const bw = vertical ? diameter : length, bh = vertical ? length : diameter
            x += (w - bw) / 2; y += (h - bh) / 2; w = bw; h = bh
        } else if (variant === "tabs") {
            const span = Math.min((vertical ? h : w) - 4, 21 * chosen.uiScale)
            const tw = vertical ? 3 : span, th = vertical ? span : 3
            x += vertical ? (edge === "left" ? w - tw : 0) : (w - tw) / 2
            y += vertical ? (h - th) / 2 : (edge === "top" ? h - th : 0)
            w = tw; h = th
        }
        const start = vertical ? y : x, end = start + (vertical ? h : w)
        const changed = Math.abs(start - targetStart) > 0.1 || Math.abs(end - targetEnd) > 0.1
        const forward = (start + end) >= (actualStart + actualEnd)
        targetKey = chosen.workspaceKey
        targetOutput = chosen.outputName
        selectionColor = chosen.stateColor
        crossStart = vertical ? x : y
        crossSize = vertical ? w : h
        targetStart = start; targetEnd = end
        if (snap || !initialized || !visible || !Theme.motionEnabled) {
            travel.stop(); actualStart = start; actualEnd = end
        } else if (changed) {
            travel.stop()
            // Leading edge moves ahead of the trailing edge, then the capsule
            // settles. A long jump never stretches across the whole strip.
            startMotion.from = actualStart; startMotion.to = start
            endMotion.from = actualEnd; endMotion.to = end
            const slow = Theme.materialMotion ? Theme.materialSpatial : Theme.motionLayout
            const fast = Theme.materialMotion ? Theme.materialFast : Theme.motionEnter
            startMotion.duration = forward ? slow : fast
            endMotion.duration = forward ? fast : slow
            travel.start()
        }
        initialized = true
        hasTarget = true
    }

    function schedule() { Qt.callLater(flow.refresh, false) }
    onSourceModelChanged: schedule()
    onScreenNameChanged: schedule()
    onVisibleChanged: { initialized = false; travel.stop(); schedule() }
    onEdgeChanged: { initialized = false; travel.stop(); schedule() }
    onVariantChanged: { initialized = false; travel.stop(); schedule() }
    Component.onCompleted: schedule()
    Connections {
        target: flow.source
        function onItemAdded() { flow.schedule() }
        function onItemRemoved() { flow.schedule() }
    }
    Connections {
        target: flow.positioner
        ignoreUnknownSignals: true
        function onPositioningComplete() { flow.schedule() }
    }
    Connections {
        target: Theme
        function onMotionEnabledChanged() { flow.refresh(true) }
    }
    Item { id: chipLayer; anchors.fill: parent }
    Rectangle {
        visible: flow.hasTarget
        x: flow.vertical ? flow.crossStart : flow.axisStart
        y: flow.vertical ? flow.axisStart : flow.crossStart
        width: flow.vertical ? flow.crossSize : flow.stretch
        height: flow.vertical ? flow.stretch : flow.crossSize
        radius: flow.variant === "tabs" ? 1.5 : Math.min(width, height) / 2
        color: flow.selectionColor
    }
    ParallelAnimation {
        id: travel
        NumberAnimation { id: startMotion; target: flow; property: "actualStart"; easing.type: Easing.OutCubic }
        NumberAnimation { id: endMotion; target: flow; property: "actualEnd"; easing.type: Easing.OutCubic }
    }
}
