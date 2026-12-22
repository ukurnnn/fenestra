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
    required property real outputWidth
    required property real outputHeight
    required property real baseWidth
    required property real baseHeight
    required property real surfaceWidth
    required property real surfaceHeight
    required property real fitScale

    readonly property bool clock: kind === "clock"
    readonly property string anchor: clock ? WidgetConfig.clockPosition : WidgetConfig.statsPosition
    readonly property real normX: clock ? WidgetConfig.clockX : WidgetConfig.statsX
    readonly property real normY: clock ? WidgetConfig.clockY : WidgetConfig.statsY
    readonly property real requestedScale: clock ? WidgetConfig.clockScale : WidgetConfig.statsScale
    readonly property real effectiveScale: Math.min(fitScale, resizing ? resizePreview : requestedScale)
    // A selected corner is panel-aware. Choosing where to put a widget by
    // hand is explicitly full-output, including the space behind bars and docks.
    readonly property bool freePlacement: anchor === "custom" || (dragging && moved)
    readonly property rect bounds: freePlacement ? safeRect : anchorRect
    readonly property real maxX: Math.max(bounds.x, bounds.x + bounds.width - surfaceWidth)
    readonly property real maxY: Math.max(bounds.y, bounds.y + bounds.height - surfaceHeight)

    property bool dragging: false
    property bool moved: false
    property point press: Qt.point(0, 0)
    property point origin: Qt.point(0, 0)
    property point preview: Qt.point(0, 0)
    readonly property real x: Geometry.clamp(dragging && moved ? preview.x
        : anchor === "custom" ? normX * outputWidth : anchor.endsWith("left") ? bounds.x : maxX, bounds.x, maxX)
    readonly property real y: Geometry.clamp(dragging && moved ? preview.y
        : anchor === "custom" ? normY * outputHeight : anchor.startsWith("top") ? bounds.y : maxY, bounds.y, maxY)

    function beginDrag(mx, my) {
        if (resizing) return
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
        preview = Qt.point(Geometry.snapAxis(origin.x + dx, safeRect.x, maxX, WidgetConfig.gridSize, WidgetConfig.gridSnap),
                           Geometry.snapAxis(origin.y + dy, safeRect.y, maxY, WidgetConfig.gridSize, WidgetConfig.gridSnap))
    }
    function endDrag() {
        if (!dragging) return
        if (moved && outputWidth > 0 && outputHeight > 0 && (x !== origin.x || y !== origin.y))
            WidgetConfig.setCustomPosition(kind, x / outputWidth, y / outputHeight)
        cancelDrag()
    }
    function cancelDrag() { dragging = false; moved = false }

    property bool resizing: false
    property real resizePreview: 1
    property real resizeStartScale: 1
    property string corner: ""
    function beginResize(handle, mx, my) {
        if (dragging) return
        corner = handle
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
        resizePreview = Math.max(0.7, Math.min(1.8, fitScale, resizeStartScale + change))
    }
    function endResize() {
        if (!resizing) return
        if (resizePreview !== requestedScale) {
            if (clock) WidgetConfig.setClockScale(resizePreview)
            else WidgetConfig.setStatsScale(resizePreview)
        }
        resizing = false
    }
    function cancelResize() { resizing = false }
}
