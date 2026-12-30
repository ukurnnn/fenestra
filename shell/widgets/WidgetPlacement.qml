pragma ComponentBehavior: Bound
import QtQml
import ".."
import "WidgetGeometry.js" as Geometry

// One coordinate system for both desktop panels. A gesture is local until
// release, so a click, a canceled grab or an unrelated config save cannot
// silently move the widget or turn an anchored placement into "custom".
QtObject {
    id: root
    required property string kind
    required property rect safeRect
    required property rect anchorRect
    required property var outputScreen
    // Wayland can change the panel's fractional DPR without changing the screen's rounded DPR.
    required property real outputScale
    // A held pointer/resize corner is expressed in this output's logical pixels.
    // Never persist coordinates from before a hotplug or a compositor scale change.
    function cancelOutputGesture() {
        if (dragging) cancelDrag()
        if (resizing) cancelResize()
    }
    onOutputScreenChanged: cancelOutputGesture()
    onOutputScaleChanged: cancelOutputGesture()
    onOutputWidthChanged: cancelOutputGesture()
    onOutputHeightChanged: cancelOutputGesture()
    required property real outputWidth
    required property real outputHeight
    required property real baseWidth
    required property real baseHeight
    required property real surfaceWidth
    required property real surfaceHeight
    required property real fitScale

    readonly property var settings: MonitorLayouts.settings(outputScreen, kind)
    readonly property var grid: WidgetConfig.gridOn(outputScreen)
    readonly property string anchor: settings.position
    readonly property real normX: settings.x
    readonly property real normY: settings.y
    readonly property real requestedScale: settings.scale
    readonly property real effectiveScale: Math.min(fitScale, resizing ? resizePreview : requestedScale)
    // A selected corner is panel-aware. Choosing where to put a widget by
    // hand is explicitly full-output, including the space behind bars and docks.
    readonly property bool freePlacement: anchor === "custom" || (dragging && moved)
    readonly property rect bounds: freePlacement ? safeRect : anchorRect
    readonly property real maxX: Math.max(bounds.x, bounds.x + bounds.width - surfaceWidth)
    readonly property real maxY: Math.max(bounds.y, bounds.y + bounds.height - surfaceHeight)

    // A Studio preview is driven by another window. Only a physical
    // desktop grab may temporarily enlarge this panel's input region.
    property bool desktopGrab: false
    readonly property bool capturing: desktopGrab && (dragging || resizing)
    property bool dragging: false
    property bool moved: false
    property point press: Qt.point(0, 0)
    property point origin: Qt.point(0, 0)
    property point preview: Qt.point(0, 0)
    readonly property bool freeResize: resizing && anchor === "custom"
    readonly property real x: Geometry.clamp(dragging && moved ? preview.x
        : freeResize ? fixedCorner.x - (corner.includes("l") ? surfaceWidth : 0)
        : anchor === "custom" ? normX * outputWidth : anchor.endsWith("left") ? bounds.x : maxX, bounds.x, maxX)
    readonly property real y: Geometry.clamp(dragging && moved ? preview.y
        : freeResize ? fixedCorner.y - (corner.includes("t") ? surfaceHeight : 0)
        : anchor === "custom" ? normY * outputHeight : anchor.startsWith("top") ? bounds.y : maxY, bounds.y, maxY)

    function beginDrag(mx, my, physical = false) {
        if (resizing) return
        desktopGrab = physical
        origin = Qt.point(x, y)
        preview = origin
        press = Qt.point(mx, my)
        moved = false
        dragging = true
    }
    function moveDrag(mx, my) {
        if (!dragging || outputWidth <= 0 || outputHeight <= 0) return
        const dx = mx - press.x, dy = my - press.y
        if (!moved && Math.max(Math.abs(dx), Math.abs(dy)) < 3) return
        moved = true
        // Switch to the manual fit before snapping: on a tiny output the
        // natural card can grow once it no longer has to avoid peripheral UI.
        preview = Qt.point(Geometry.snapAxis(origin.x + dx, safeRect.x, maxX, grid.size, grid.snap),
                           Geometry.snapAxis(origin.y + dy, safeRect.y, maxY, grid.size, grid.snap))
    }
    // Keep a single undo step and one disk write for a free resize,
    // where both the scale and the opposite corner must be preserved.
    function commit(changes) {
        if (!outputScreen || !MonitorLayouts.idFor(outputScreen)) return
        WidgetConfig.placementStarting()
        if (WidgetConfig.perScreen(outputScreen)) {
            MonitorLayouts.patch(outputScreen, kind, changes)
        } else {
            if (changes.scale !== undefined) WidgetConfig.previewScale(kind, changes.scale)
            if (changes.position === "custom") WidgetConfig.previewCustomPosition(kind, changes.x, changes.y)
            WidgetConfig.save()
        }
        WidgetConfig.placementFinished()
    }
    function endDrag() {
        if (!dragging) return
        if (moved && outputWidth > 0 && outputHeight > 0 && (x !== origin.x || y !== origin.y)) {
            commit({position:"custom", x:x / outputWidth, y:y / outputHeight})
        }
        cancelDrag()
    }
    function cancelDrag() { dragging = false; moved = false }

    property bool resizing: false
    property real resizePreview: 1
    property real resizeStartScale: 1
    property string corner: ""
    property point fixedCorner: Qt.point(0, 0)
    function beginResize(handle, mx, my, physical = false) {
        if (dragging) return
        desktopGrab = physical
        corner = handle
        fixedCorner = Qt.point(x + (handle.includes("l") ? surfaceWidth : 0),
                               y + (handle.includes("t") ? surfaceHeight : 0))
        press = Qt.point(mx, my)
        resizeStartScale = effectiveScale
        resizePreview = requestedScale
        resizing = true
    }
    function moveResize(mx, my) {
        if (!resizing || !baseWidth || !baseHeight) return
        const dx = mx - press.x, dy = my - press.y
        if (dx === 0 && dy === 0) { resizePreview = requestedScale; return }
        const horizontal = corner.includes("r") ? dx : -dx
        const vertical = corner.includes("b") ? dy : -dy
        const change = (horizontal / baseWidth + vertical / baseHeight) / 2
        // An anchored preset keeps its configured corner. For a manually
        // placed card the opposite handle stays fixed, even at output edges.
        let limit = fitScale
        if (freeResize) {
            const roomX = corner.includes("l") ? fixedCorner.x - bounds.x : bounds.x + bounds.width - fixedCorner.x
            const roomY = corner.includes("t") ? fixedCorner.y - bounds.y : bounds.y + bounds.height - fixedCorner.y
            // Integer-rounded surface dimensions must not shrink a card just
            // because its existing scale is a fraction wider than room/base.
            limit = Math.max(resizeStartScale, Math.min(limit, roomX / baseWidth, roomY / baseHeight))
        }
        resizePreview = Math.max(0.7, Math.min(1.8, limit, resizeStartScale + change))
    }
    function endResize() {
        if (!resizing) return
        if (resizePreview !== requestedScale) {
            if (freeResize && outputWidth > 0 && outputHeight > 0)
                commit({scale:resizePreview, position:"custom", x:x / outputWidth, y:y / outputHeight})
            else commit({scale:resizePreview})
        }
        resizing = false
    }
    function cancelResize() { resizing = false }
}
