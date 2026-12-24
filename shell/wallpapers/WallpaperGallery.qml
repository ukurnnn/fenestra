pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import ".."

// The panel owns selection and actions. This view only filters/navigates paths;
// no file writes, backend processes or global theme mutations happen here.
Item {
    id: gallery
    objectName: "wallpaperGallery"
    property var items: []
    property string selectedPath: ""
    property string query: ""
    property bool favoritesOnly: false
    property bool busy: false
    signal selectRequested(string path)
    signal favoriteRequested(string path)
    signal applyRequested(string path)

    readonly property real uiScale: Math.min(1.5, Math.max(.8, FontConfig.scale))
    readonly property real gap: Math.max(6, Math.round(10 * uiScale))
    // A shallow viewport should show useful rows, not just oversized crops.
    readonly property bool compactHeight: grid.height > 0 && grid.height < Math.round(180 * uiScale)
    readonly property int columns: Math.max(1, Math.min(4, Math.floor((grid.width + gap)
        / (Math.round((compactHeight ? 155 : 200) * uiScale) + gap))))
    readonly property var filteredItems: {
        const terms = query.toLowerCase().trim().split(/\s+/).filter(Boolean)
        return (Array.isArray(items) ? items : []).filter(entry => {
            if (!entry || !entry.path || (favoritesOnly && entry.favorite !== true)) return false
            const name = String(entry.name || "").toLowerCase()
            const base = String(entry.path).split("/").pop().toLowerCase()
            return terms.every(term => name.includes(term) || base.includes(term))
        })
    }
    readonly property int visibleCount: filteredItems.length
    readonly property int favoriteCount: (Array.isArray(items) ? items : []).filter(entry => entry?.favorite === true).length
    readonly property int selectedIndex: filteredItems.findIndex(entry => entry.path === selectedPath)

    function navigateTo(index) {
        if (index < 0 || index >= filteredItems.length) return false
        const path = String(filteredItems[index].path)
        grid.positionViewAtIndex(index, GridView.Contain)
        selectRequested(path)
        return true
    }
    function moveSelection(direction) {
        if (!filteredItems.length) return false
        const keys = { [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down",
            [Qt.Key_Home]: "home", [Qt.Key_End]: "end", [Qt.Key_PageUp]: "pageup", [Qt.Key_PageDown]: "pagedown" }
        const dir = String(keys[direction] || direction).toLowerCase()
        let target = selectedIndex
        if (dir === "home") target = 0
        else if (dir === "end") target = filteredItems.length - 1
        else if (["left", "right", "up", "down", "pageup", "pagedown"].includes(dir)) {
            if (target < 0) target = 0
            else {
                const stride = Math.max(1, Math.floor(grid.height / Math.max(1, grid.cellHeight))) * columns
                if (dir === "left") target--
                else if (dir === "right") target++
                else if (dir === "up") target -= columns
                else if (dir === "down") target += columns
                else if (dir === "pageup") target -= stride
                else target += stride
                target = Math.max(0, Math.min(filteredItems.length - 1, target))
            }
        } else return false
        return navigateTo(target)
    }
    function activateSelection() {
        if (busy || selectedIndex < 0) return false
        applyRequested(selectedPath)
        return true
    }
    function toggleSelectedFavorite() {
        if (busy || selectedIndex < 0) return false
        favoriteRequested(selectedPath)
        return true
    }
    function keepSelectionVisible() {
        Qt.callLater(() => {
            if (gallery.selectedIndex >= 0 && gallery.visible && grid.height > 0)
                grid.positionViewAtIndex(gallery.selectedIndex, GridView.Contain)
        })
    }
    onSelectedIndexChanged: keepSelectionVisible()
    onColumnsChanged: keepSelectionVisible()
    onHeightChanged: keepSelectionVisible()

    GridView {
        id: grid
        objectName: "wallpaperGrid"
        anchors.fill: parent
        anchors.rightMargin: Math.round(10 * gallery.uiScale)
        model: gallery.filteredItems
        cellWidth: Math.max(1, Math.floor(width / gallery.columns))
        // Preserve a spacious 16:9 thumbnail on normal displays. In shallow
        // viewports (e.g. 840x540 at 150%), fit at least one full row,
        // including the label strip; the thumbnail crops rather than the
        // metadata. A minimum usable height keeps extreme resize states safe.
        readonly property real naturalCellHeight: Math.round(Math.max(72 * gallery.uiScale,
            (cellWidth - gallery.gap - 2 * Math.round(8 * gallery.uiScale)) * 9 / 16)
            + Math.round(54 * gallery.uiScale) + gallery.gap)
        cellHeight: Math.max(Math.round(84 * gallery.uiScale) + gallery.gap,
            Math.min(naturalCellHeight, Math.floor(height)))
        currentIndex: gallery.selectedIndex
        keyNavigationEnabled: false
        clip: true
        cacheBuffer: cellHeight
        boundsBehavior: Flickable.StopAtBounds
        pixelAligned: true
        reuseItems: true
        delegate: Item {
            id: cell
            required property var modelData
            width: grid.cellWidth
            height: grid.cellHeight
            WallpaperCard {
                anchors.fill: parent
                anchors.margins: gallery.gap / 2
                entry: cell.modelData
                selected: entry.path === gallery.selectedPath
                busy: gallery.busy
                onSelectRequested: path => gallery.selectRequested(path)
                onApplyRequested: path => gallery.applyRequested(path)
                onFavoriteRequested: path => gallery.favoriteRequested(path)
            }
        }
        ScrollBar.vertical: ScrollBar {
            parent: gallery
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.round(7 * gallery.uiScale)
            policy: grid.contentHeight > grid.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            contentItem: Rectangle {
                radius: width / 2
                color: parent.pressed ? Theme.accent : Theme.overlay
                opacity: .8
            }
            background: Rectangle { radius: width / 2; color: "transparent" }
        }
    }
    Column {
        visible: gallery.visibleCount === 0
        width: Math.max(1, gallery.width - 24 * gallery.uiScale)
        anchors.centerIn: parent
        spacing: Math.round(9 * gallery.uiScale)
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: gallery.favoritesOnly ? "♡" : "▧"
            color: Theme.fgMuted
            font.pixelSize: Math.round(36 * gallery.uiScale)
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: gallery.query.trim() !== "" ? I18n.t("Ничего не найдено", "No matches")
                : gallery.favoritesOnly ? I18n.t("Пока нет избранного", "No favorites yet")
                : I18n.t("В коллекции пока нет обоев", "Your collection is empty")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round(15 * gallery.uiScale)
            font.weight: Font.DemiBold
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: gallery.query.trim() !== "" ? I18n.t("Попробуйте другое название", "Try a different search")
                : gallery.favoritesOnly ? I18n.t("Нажмите на сердце рядом с обоями", "Tap a wallpaper's heart to save it")
                : I18n.t("Добавьте изображения в папку обоев", "Add images to your wallpaper folder")
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round(11 * gallery.uiScale)
        }
    }
}
