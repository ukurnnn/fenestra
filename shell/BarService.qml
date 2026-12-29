import QtQuick

// One producer per data source. Views can be mounted, moved or destroyed
// independently. Only the aggregate demand starts or stops background work.
Item {
    property var views: []
    readonly property bool requested: views.some(view => view?.subscribed === true)
    function attach(view) { views = views.concat([view]) }
    function detach(view) { views = views.filter(v => v && v !== view) }

    // Observe the actual row offsets and scroll position. Mapping once with
    // mapToItem() alone would miss changes to the ancestors' coordinates.
    function inViewport(view, viewport) {
        if (!viewport) return true
        let left = 0, item = view
        while (item && item !== viewport.contentItem) {
            left += item.x
            item = item.parent
        }
        return !!item && left < viewport.contentX + viewport.width && left + view.width > viewport.contentX
    }
}
