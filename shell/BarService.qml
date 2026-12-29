import QtQuick

// One producer per data source. Views can be mounted, moved or destroyed
// independently. Only the aggregate demand starts or stops background work.
Item {
    property var views: []
    readonly property bool requested: views.some(view => view?.subscribed === true)
    function attach(view) { views = views.concat([view]) }
    function detach(view) { views = views.filter(v => v && v !== view) }
}
