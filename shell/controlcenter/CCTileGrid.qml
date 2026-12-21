pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."

Item {
    id: grid

    property var model: []
    property Component tileDelegate: null
    property int minTileWidth: 110
    property int tileHeight: 84
    property int spacing: Theme.tileGridGap
    property int maxColumns: 0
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
    readonly property real tileWidth: (width - (columns - 1) * spacing) / columns
    readonly property int count: tiles.count
    readonly property int rows: Math.ceil(count / columns)

    function itemAt(index) { return tiles.itemAt(index) }

    implicitWidth: layout.implicitWidth
    implicitHeight: layout.implicitHeight

    GridLayout {
        id: layout
        anchors.fill: parent
        columns: grid.columns
        columnSpacing: spacing
        rowSpacing: spacing

        Repeater {
            id: tiles
            model: grid.model
            delegate: grid.tileDelegate
        }
    }
}
