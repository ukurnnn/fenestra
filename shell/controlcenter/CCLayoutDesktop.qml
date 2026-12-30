pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import ".."
import "../widgets/WidgetGeometry.js" as Geometry

// Project the entire compositor space with one scale. ShellScreen geometry is
// already logical and rotated. DPR is only for display and gesture invalidation.
Rectangle {
    id: desktop
    required property var controller
    required property var output
    required property string selection
    required property bool watchingBar
    signal picked(var screen, string part)
    signal dropped(string part, var source, var destination, var changes)

    color: Theme.glassPanelStrong
    border.color: Theme.glassBorderStrong
    radius: Theme.tileRadius
    clip: true
    readonly property var outputs: visible ? Quickshell.screens.filter(s => s.width > 0 && s.height > 0) : []
    readonly property var layout: outputs.map(s => ({
        x:s.x, y:s.y, w:s.width, h:s.height, scale:MonitorLayouts.scaleFor(s), screen:s
    }))
    readonly property rect area: {
        if (!layout.length) return Qt.rect(0, 0, 1, 1)
        const left = Math.min(...layout.map(o => o.x))
        const top = Math.min(...layout.map(o => o.y))
        return Qt.rect(left, top, Math.max(...layout.map(o => o.x + o.w)) - left,
            Math.max(...layout.map(o => o.y + o.h)) - top)
    }
    readonly property real ratio: Math.max(0, Math.min((width - 24) / area.width, (height - 24) / area.height))
    readonly property real offsetX: (width - area.width * ratio) / 2
    readonly property real offsetY: (height - area.height * ratio) / 2

    // A transfer is a preview until release. Even in the gaps between outputs
    // retain the grab, but never turn a gap into a write to either profile.
    property CCLayoutMonitor origin: null
    property var preview: null
    function begin(plan) {
        cancelGesture()
        origin = plan
    }
    function clear(plan) {
        if (origin === plan) {
            origin = null
            preview = null
        }
    }
    function cancelGesture() {
        if (origin) origin.cancelGesture()
        preview = null
    }
    onLayoutChanged: cancelGesture()
    onRatioChanged: cancelGesture()
    onOutputChanged: cancelGesture()
    function track(part, p, drag) {
        if (!origin || ratio <= 0) return false
        const globalX = area.x + (p.x - offsetX) / ratio
        const globalY = area.y + (p.y - offsetY) / ratio
        const dest = layout.find(o => globalX >= o.x && globalX < o.x + o.w
                                     && globalY >= o.y && globalY < o.y + o.h)
        if (!dest) {
            preview = { part }
            return true
        }
        const x = globalX - dest.x, y = globalY - dest.y
        if (!drag) {
            const distances = [x, dest.w - x, y, dest.h - y]
            if (part === "extensions") distances.length = 2
            const position = ["left", "right", "top", "bottom"][distances.indexOf(Math.min(...distances))]
            preview = {part, target:dest.screen, changes:{position}}
            return true
        }
        // Keep local drag/resize in WidgetPlacement, including its live preview.
        if (dest.screen === origin.output) {
            preview = null
            return false
        }
        const w = drag.widget
        const fit = Math.min(w.requestedScale, dest.w / w.baseWidth, dest.h / w.baseHeight)
        const width = Math.round(w.baseWidth * fit), height = Math.round(w.baseHeight * fit)
        const grid = WidgetConfig.gridOn(dest.screen)
        const snap = (value, limit) => Geometry.snapAxis(value, 0, limit, grid.size, grid.snap)
        const dx = snap(x - drag.grabX * width, dest.w - width)
        const dy = snap(y - drag.grabY * height, dest.h - height)
        preview = {part, target:dest.screen, box:Qt.rect(dx, dy, width, height),
                   changes:{position:"custom", x:dx / dest.w, y:dy / dest.h}}
        return true
    }
    function finish() {
        const source = origin?.output
        const drop = preview
        cancelGesture()
        if (source && drop?.target && outputs.includes(source) && outputs.includes(drop.target))
            dropped(drop.part, source, drop.target, drop.changes)
    }

    Repeater {
        model: desktop.outputs
        CCLayoutMonitor {
            id: frame
            required property var modelData
            desktopMap: desktop
            output: modelData
            controller: desktop.controller
            watchingBar: desktop.watchingBar
            selection: desktop.output === output ? desktop.selection : ""
            x: desktop.offsetX + ((output?.x ?? 0) - desktop.area.x) * desktop.ratio
            y: desktop.offsetY + ((output?.y ?? 0) - desktop.area.y) * desktop.ratio
            width: ow * desktop.ratio
            height: oh * desktop.ratio
            onPicked: part => desktop.picked(frame.output, part)
        }
    }
}
