pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

Item {
    id: grid

    property var model: []
    property Component tileDelegate: null
    property int minTileWidth: 110
    property int tileHeight: 84
    property int spacing: 10
    property int maxColumns: 0
    // A positive cap keeps short action rows compact and left-aligned; choices
    // that intentionally span the page retain the original behavior with 0.
    property int maxTileWidth: 0
    // true (по умолчанию): ряд из меньшего числа карточек занимает всю ширину
    // (колонки сжимаются под их количество). false: ширина колонки считается
    // без учёта числа карточек — плитки не растягиваются, когда сетей меньше,
    // чем колонок (список Wi-Fi).
    property bool shrinkToCount: true

    readonly property int columns: {
        var cap = grid.maxColumns > 0 ? grid.maxColumns : 1000
        var fit = Math.floor((grid.width + grid.spacing) / (grid.minTileWidth + grid.spacing))
        // Ряд всегда занимает всю ширину: число колонок ограничено и числом
        // карточек, иначе GridLayout растягивает пустые колонки и разносит
        // карточки по краям с огромными зазорами.
        var byFit = Math.max(1, Math.min(cap, fit))
        return tiles.count > 0 && grid.shrinkToCount ? Math.min(byFit, tiles.count) : byFit
    }
    readonly property real availableTileWidth: Math.max(0, (width - (columns - 1) * spacing) / columns)
    // GridLayout rounds each preferred width up independently. Allocate
    // whole logical pixels up front so the last column cannot overshoot.
    readonly property real tileWidth: Math.floor(maxTileWidth > 0
        ? Math.min(maxTileWidth, availableTileWidth) : availableTileWidth)
    readonly property int count: tiles.count
    readonly property int rows: Math.ceil(count / columns)

    function itemAt(index) { return tiles.itemAt(index) }

    implicitWidth: layout.implicitWidth
    implicitHeight: layout.implicitHeight

    GridLayout {
        id: layout
        anchors.top: parent.top
        anchors.left: parent.left
        // Size the actual layout, not only its delegates: a filling delegate
        // would otherwise expand back past the cap. A partial row stays left.
        readonly property int occupiedColumns: Math.min(grid.columns, grid.count)
        width: grid.maxTileWidth > 0
            ? Math.min(grid.width, occupiedColumns * grid.tileWidth + Math.max(0, occupiedColumns - 1) * grid.spacing)
            : grid.width
        // The parent can reserve more space than necessary; rows still use
        // their preferred heights instead of being stretched across it.
        height: implicitHeight
        columns: grid.columns
        columnSpacing: grid.spacing
        rowSpacing: grid.spacing

        Repeater {
            id: tiles
            model: grid.model
            delegate: grid.tileDelegate
        }
    }
}
