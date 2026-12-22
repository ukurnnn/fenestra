pragma ComponentBehavior: Bound
import QtQuick
import "Clipboard.js" as Clipboard
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "menuparts" as MenuParts

PopupPanel {
    id: root
    WlrLayershell.namespace: "quickshell-clipboard"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? clipboardBox : null; radius: clipboardBox.radius }
    }

    property var items: []
    property string searchText: ""
    property var filteredItems: []

    IpcHandler {
        target: "clipboard"
        function toggle(): void { root.togglePanel() }
    }

    readonly property int retentionDays: {
        const raw = Quickshell.env("FENESTRA_CLIPBOARD_DAYS") || ""
        return /^[1-9][0-9]{0,2}$/.test(raw) ? Number(raw) : 0
    }
    property string pending: ""
    property bool failed: false
    property int sessionSerial: 0
    property bool refreshWhenIdle: false
    property int selected: -1
    property string hiddenId: ""
    property string imageId: ""
    property string previewUrl: ""
    property bool previewFailed: false
    readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("tools/clipboard.py")).replace(/^file:\/\//, ""))

    function resetPreview() {
        imageId = ""
        previewUrl = ""
        previewFailed = false
    }

    function showPreview(row) {
        if (row.hidden || row.kind !== "image" || previewProc.running) return
        resetPreview()
        imageId = row.id
        previewProc.requestId = imageId
        previewProc.command = ["python3", helper, "thumbnail", imageId]
        previewProc.running = true
    }

    Process {
        id: previewProc
        property string requestId: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.visible || root.closing || root.imageId !== previewProc.requestId) return
                try { root.previewUrl = JSON.parse(this.text || "null") || "" } catch (e) { root.previewUrl = "" }
                root.previewFailed = !root.previewUrl
            }
        }
    }

    function refresh(action = "list", id = "") {
        if (listProc.running) {
            if (action === "list") refreshWhenIdle = true
            return
        }
        listProc.requestSerial = sessionSerial
        pending = ""
        failed = false
        resetPreview()
        listProc.command = ["python3", helper, action, id]
        listProc.running = true
    }

    function filterItems(query) {
        filteredItems = Clipboard.matches(items, query)
        selected = filteredItems.length ? 0 : -1
        itemsList.contentY = 0
        if (sheet.shortForm) sheet.contentY = 0
    }

    function selectItem(index) {
        if (!filteredItems.length) return
        if (pending) pending = ""
        selected = Math.max(0, Math.min(filteredItems.length - 1, index))
        const top = Math.floor(selected / itemsGrid.cols) * (itemsGrid.tileH + itemsGrid.gap)
        if (sheet.shortForm) sheet.reveal(itemsList, top, itemsGrid.tileH)
        else itemsList.contentY = Math.max(0, Math.min(Math.max(0, itemsList.contentHeight - itemsList.height),
            Math.min(top, Math.max(itemsList.contentY, top + itemsGrid.tileH - itemsList.height))))
    }

    function copyItem(row, confirmed) {
        if (!row) return
        if (row.hidden && !confirmed) {
            hiddenId = row.id
            pending = "copyHidden"
            return
        }
        const command = Clipboard.copy(row.id, row.hidden)
        if (command) Quickshell.execDetached(command)
        root.dismiss()
    }
    function confirmPending() {
        if (pending === "copyHidden") copyItem(items.find(it => it.id === hiddenId && it.hidden), true)
        else if (pending) refresh(pending)
    }

    Process {
        id: listProc
        property int requestSerial: -1
        onExited: if (root.refreshWhenIdle) Qt.callLater(root.refreshAgain)
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.visible || root.closing || listProc.requestSerial !== root.sessionSerial) return
                const data = Clipboard.parseRows(this.text)
                root.failed = !data
                root.items = data || []
                root.filterItems(root.searchText)
            }
        }
    }

    onClosingChanged: if (!closing && visible) { resetSession(); Qt.callLater(focusSearch) }
    function focusSearch() { if (visible && !closing) searchField.forceActiveFocus() }
    onVisibleChanged: resetSession()
    function refreshAgain() {
        if (!refreshWhenIdle || listProc.running) return
        refreshWhenIdle = false
        if (visible && !closing) refresh()
    }
    function goBack() {
        if (pending) { pending = ""; focusSearch() }
        else if (imageId) { resetPreview(); focusSearch() }
        else dismiss()
    }
    function resetSession() {
        sessionSerial++
        refreshWhenIdle = false
        sheet.contentY = 0
        pending = ""
        hiddenId = ""
        resetPreview()
        searchField.text = ""
        items = []
        filteredItems = []
        if (visible) {
            root.refresh()
            focusSearch()
        }
    }

    CloseHandler {
        target: root
    }

    GlassSurface {
        id: clipboardBox
        Keys.onEscapePressed: event => { root.goBack(); event.accepted = true }
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom

        width: Math.max(0, Math.min(600, parent.width - 16))
        height: Math.max(1, Math.min(420 * Theme.popupWidthScale, parent.height - 24))
        anchors.bottomMargin: 12
        radius: Theme.popupRadius
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        animateColor: true
        opacity: root.revealProgress
        scale: root.popupScale
        transformOrigin: Item.Bottom

        MouseArea { anchors.fill: parent; onClicked: {} }

        // Below the normal dialog height the header, especially a translated
        // confirmation, can occupy the whole card. Give the sheet one scroll
        // owner in this mode rather than squeezing the result list to zero.
        Flickable {
            id: sheet
            anchors.fill: parent
            anchors.margins: Math.min(Theme.popupInset, Math.max(8, Math.floor(parent.height / 16)))
            readonly property bool shortForm: height < 300 * Theme.popupWidthScale
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: form.height
            interactive: contentHeight > height + 1
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            function reveal(item, localY, extent) {
                if (!item || contentHeight <= height) return
                const y = item.mapToItem(form, 0, localY).y
                contentY = Math.max(0, Math.min(contentHeight - height,
                    Math.min(y, Math.max(contentY, y + extent - height))))
            }

            ColumnLayout {
                id: form
                width: sheet.width
                height: Math.max(sheet.height, implicitHeight)
                spacing: sheet.shortForm ? 5 : 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: "󰅇"; color: Theme.accent; font.family: FontConfig.family
                        font.pixelSize: Math.round(18 * FontConfig.scale)
                    }
                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("Буфер обмена", "Clipboard")
                        color: Theme.fg; font.family: FontConfig.family
                        font.pixelSize: Math.round(16 * FontConfig.scale); font.bold: true
                        elide: Text.ElideRight
                    }
                    MenuParts.PopupAction {
                        text: "×"; accessibleLabel: I18n.t("Закрыть", "Close")
                        font.pixelSize: Math.round(19 * FontConfig.scale); hoverInk: Theme.red
                        onClicked: root.dismiss()
                    }
                }

                // Keep the title and close button stable while a longer RU/EN
                // confirmation wraps on narrow outputs.
                RowLayout {
                    visible: root.pending !== ""
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        Layout.fillWidth: true; wrapMode: Text.Wrap
                        color: Theme.fg
                        font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                        text: root.pending === "forget-hidden" ? I18n.t("Удалить все скрытые записи?", "Delete all concealed entries?")
                            : root.pending === "copyHidden" ? I18n.t("Скопировать скрытую запись?", "Copy concealed entry?")
                            : root.pending === "wipe" ? I18n.t("Удалить всё, включая ★?", "Delete all including ★?")
                            : I18n.t("Удалить старые без ★?", "Delete older unpinned entries?")
                    }
                    MenuParts.PopupAction {
                        text: root.pending === "copyHidden" ? I18n.t("Копировать", "Copy") : I18n.t("Удалить", "Delete")
                        ink: root.pending === "copyHidden" ? Theme.accent : Theme.red
                        onClicked: root.confirmPending()
                    }
                    MenuParts.PopupAction {
                        text: I18n.t("Отмена", "Cancel")
                        onClicked: { root.pending = ""; root.focusSearch() }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(40 * Theme.popupWidthScale)
                    radius: 8
                    color: Theme.chipFill

                    TextField {
                        id: searchField
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        placeholderText: I18n.t("Поиск...", "Search…")
                        Accessible.name: I18n.t("Поиск по истории буфера", "Search clipboard history")
                        placeholderTextColor: Theme.fgMuted
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((13) * FontConfig.scale)
                        background: null
                        focus: true
                        selectByMouse: true

                        onAccepted: {
                            if (root.pending) root.confirmPending()
                            else root.copyItem(root.filteredItems[root.selected], false)
                        }
                        onTextChanged: {
                            root.searchText = text
                            root.pending = ""
                            root.resetPreview()
                            root.filterItems(text)
                        }

                        Keys.onPressed: (event) => {
                            if (event.key === Qt.Key_P && (event.modifiers & Qt.ControlModifier)) {
                                const row = root.filteredItems[root.selected]
                                if (row && row.kind === "image") root.showPreview(row)
                                event.accepted = true
                            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                                root.selectItem(root.selected + (event.key === Qt.Key_Down ? 1 : -1))
                                event.accepted = true
                            } else if (event.key === Qt.Key_Escape) {
                                root.goBack()
                                event.accepted = true
                            }
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    visible: root.pending === "" && root.items.length > 0
                    spacing: 4
                    MenuParts.PopupAction {
                        visible: root.items.length > (root.retentionDays ? 0 : 50)
                        text: root.retentionDays ? I18n.t("Старше %1 дн.", "Older than %1d").arg(root.retentionDays)
                                                 : I18n.t("Оставить 50 + ★", "Keep 50 + ★")
                        onClicked: root.pending = root.retentionDays ? "expire" : "trim"
                    }
                    MenuParts.PopupAction {
                        visible: root.items.some(it => it.hidden)
                        text: I18n.t("Удалить скрытые…", "Forget concealed…")
                        onClicked: root.pending = "forget-hidden"
                    }
                    MenuParts.PopupAction {
                        text: I18n.t("Удалить всё", "Clear all")
                        hoverInk: Theme.red
                        onClicked: root.pending = "wipe"
                    }
                }
                RowLayout {
                    visible: root.imageId !== ""
                    Layout.fillWidth: true
                    Layout.preferredHeight: 60
                    Image {
                        source: root.previewUrl
                        cache: false
                        fillMode: Image.PreserveAspectFit
                        Layout.preferredWidth: 120
                        Layout.preferredHeight: 58
                    }
                    Text {
                        Layout.fillWidth: true
                        color: Theme.fg
                        font.family: FontConfig.family
                        wrapMode: Text.Wrap
                        text: root.previewFailed ? I18n.t("Нет миниатюры (нужен Pillow; до 8 МиБ / 16 Мп).", "Preview unavailable (needs Pillow; max 8 MiB / 16 MP).")
                            : root.previewUrl ? I18n.t("Миниатюра", "Image preview") : I18n.t("Загрузка…", "Loading…")
                    }
                    MenuParts.PopupAction { text: I18n.t("Скрыть", "Hide"); onClicked: root.resetPreview() }
                }
                Flickable {
                    id: itemsList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: root.filteredItems.length
                        ? (sheet.shortForm ? itemsWrap.height : Math.min(90, itemsGrid.tileH))
                        : emptyMessage.implicitHeight
                    Layout.preferredHeight: Layout.minimumHeight
                    interactive: !sheet.shortForm && contentHeight > height + 1
                    clip: true
                    contentWidth: width
                    contentHeight: root.filteredItems.length ? itemsWrap.height
                        : Math.max(height, emptyMessage.implicitHeight)
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    Item {
                        id: itemsWrap
                        width: parent.width
                        height: itemsGrid.tileRows * itemsGrid.tileH + Math.max(0, itemsGrid.tileRows - 1) * 10

                        GridLayout {
                            id: itemsGrid
                            anchors.top: parent.top
                            width: parent.width
                            readonly property int tileW: Math.max(1, Math.min(width, Math.round(178 * Theme.popupWidthScale)))
                            readonly property int tileH: Math.round(84 * Theme.popupWidthScale)
                            readonly property int gap: 10
                            readonly property int cols: Math.max(1, Math.min(rep.count, Math.floor((width + gap) / (tileW + gap))))
                            readonly property int tileRows: Math.ceil(rep.count / cols)
                            columns: cols
                            columnSpacing: gap
                            rowSpacing: gap

                            Repeater {
                                id: rep
                                model: root.filteredItems

                                delegate: Rectangle {
                                    id: clipTile
                                    required property var modelData
                                    required property int index

                                    Accessible.role: Accessible.Button
                                    Accessible.name: previewText.text
                                    Accessible.onPressAction: root.copyItem(modelData, false)
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: itemsGrid.tileH
                                    radius: Theme.tileRadius
                                    color: Theme.emphasis(false, false, hoverArea.containsMouse)
                                    border.color: root.selected === index ? Theme.accent : Theme.glassBorder
                                    border.width: 1

                                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                    Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                    MenuParts.PopupAction {
                                        z: 2
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.margins: 3
                                        visible: !clipTile.modelData.hidden
                                        text: clipTile.modelData.pinned ? "★" : "☆"
                                        accessibleLabel: clipTile.modelData.pinned ? I18n.t("Открепить", "Unpin entry") : I18n.t("Закрепить", "Pin entry")
                                        ink: clipTile.modelData.pinned ? Theme.accent : Theme.fgMuted
                                        font.pixelSize: Math.round(15 * FontConfig.scale)
                                        onClicked: root.refresh("toggle", clipTile.modelData.id)
                                    }
                                    MenuParts.PopupAction {
                                        z: 2
                                        visible: clipTile.modelData.kind === "image" && !clipTile.modelData.hidden
                                        anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 3
                                        text: I18n.t("Миниатюра", "Preview")
                                        onClicked: root.showPreview(clipTile.modelData)
                                    }
                                    MenuParts.PopupAction {
                                        id: deleteGlyph; z: 2
                                        anchors.left: parent.left; anchors.top: parent.top
                                        anchors.leftMargin: clipTile.modelData.hidden ? 3 : 38
                                        anchors.topMargin: 3
                                        text: "󰆴"; accessibleLabel: I18n.t("Удалить запись", "Delete entry")
                                        font.pixelSize: Math.round(14 * FontConfig.scale); hoverInk: Theme.red
                                        onClicked: root.refresh("delete", clipTile.modelData.id)
                                    }

                                    Text {
                                        id: previewText
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.top: deleteGlyph.bottom
                                        anchors.topMargin: 4
                                        width: Math.max(1, parent.width - 20)
                                        height: Math.round(38 * Theme.popupWidthScale)
                                        horizontalAlignment: Text.AlignHCenter
                                        textFormat: Text.PlainText
                                        text: {
                                            if (clipTile.modelData.hidden) return I18n.t("Скрыто", "Sensitive • hidden")
                                            if (clipTile.modelData.kind === "image") return clipTile.modelData.format + " · " + clipTile.modelData.dimensions
                                            var t = clipTile.modelData.text
                                            if (t.length > 150) return t.substring(0, 150) + "..."
                                            return t
                                        }
                                        color: hoverArea.containsMouse ? Theme.accentInk : Theme.fg
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round((10) * FontConfig.scale)
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                    }

                                    MouseArea {
                                        id: hoverArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.copyItem(clipTile.modelData, false)
                                        propagateComposedEvents: true
                                    }
                                }
                            }
                        }
                    }

                    StatusMessage {
                        id: emptyMessage
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Math.max(0, (itemsList.height - height) / 2)
                        width: Math.max(1, Math.min(300 * Theme.popupWidthScale, itemsList.width - 12))
                        compact: sheet.shortForm || sheet.height < 380 * Theme.popupWidthScale
                        kind: root.failed ? "error" : "empty"
                        visible: root.filteredItems.length === 0
                        maxWidth: 300
                        icon: "󰅇"
                        title: listProc.running ? I18n.t("Загрузка…", "Loading…") : root.failed ? I18n.t("Ошибка истории", "History unavailable") : root.searchText === "" ? I18n.t("История пуста", "History is empty") : I18n.t("Ничего не найдено", "No results")
                        hint: listProc.running ? "" : root.failed ? I18n.t("Проверьте cliphist", "Check cliphist") : root.searchText === "" ? I18n.t("Скопируйте что-нибудь — записи появятся здесь", "Copy something to see it here") : I18n.t("Измените запрос или очистите поиск", "Change or clear your search")
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: !sheet.shortForm
                    text: I18n.t("↑↓ выбор · Enter копировать · Ctrl+P миниатюра", "↑↓ select · Enter copy · Ctrl+P preview")
                    color: Theme.fgMuted; elide: Text.ElideRight
                    font.family: FontConfig.family; font.pixelSize: Math.round(10 * FontConfig.scale)
                }
            }
        }
    }
}
