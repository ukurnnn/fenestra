pragma ComponentBehavior: Bound
import QtQuick
import "Clipboard.js" as Clipboard
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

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
                if (!root.visible || root.imageId !== previewProc.requestId) return
                try { root.previewUrl = JSON.parse(this.text || "null") || "" } catch (e) { root.previewUrl = "" }
                root.previewFailed = !root.previewUrl
            }
        }
    }

    function refresh(action = "list", id = "") {
        if (listProc.running) return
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
    }

    function selectItem(index) {
        if (!filteredItems.length) return
        if (pending) pending = ""
        selected = Math.max(0, Math.min(filteredItems.length - 1, index))
        const top = Math.floor(selected / itemsGrid.cols) * (itemsGrid.tileH + itemsGrid.gap)
        itemsList.contentY = Math.max(0, Math.min(Math.max(0, itemsList.contentHeight - itemsList.height),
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
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.visible) return
                const data = Clipboard.parseRows(this.text)
                root.failed = !data
                root.items = data || []
                root.filterItems(root.searchText)
            }
        }
    }

    onClosingChanged: if (!closing && visible) resetSession()
    onVisibleChanged: resetSession()
    function resetSession() {
        pending = ""
        hiddenId = ""
        resetPreview()
        searchField.text = ""
        items = []
        filteredItems = []
        if (visible) {
            root.refresh()
            searchField.forceActiveFocus()
        }
    }

    component ActionLabel: Text {
        signal triggered()
        color: hit.containsMouse ? Theme.accent : Theme.fgMuted
        font.family: FontConfig.family
        font.pixelSize: Math.round(11 * FontConfig.scale)
        MouseArea {
            id: hit
            anchors.fill: parent
            anchors.margins: -3
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.triggered()
        }
    }

    CloseHandler {
        target: root
    }

    GlassSurface {
        id: clipboardBox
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

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.popupInset
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "󰅇"
                    color: Theme.accent
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((18) * FontConfig.scale)}

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Буфер обмена", "Clipboard")
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((16) * FontConfig.scale)
                    font.bold: true
                }

                ActionLabel {
                    visible: root.pending === "" && root.items.length > (root.retentionDays ? 0 : 50)
                    text: root.retentionDays ? I18n.t("Старше %1 дн.", "Older than %1d").arg(root.retentionDays)
                                             : I18n.t("Оставить 50 + ★", "Keep 50 + ★")
                    onTriggered: root.pending = root.retentionDays ? "expire" : "trim"
                }

                ActionLabel {
                    visible: root.pending === "" && root.items.length > 0
                    text: I18n.t("Удалить всё", "Clear all")
                    onTriggered: root.pending = "wipe"
                }

                ActionLabel {
                    visible: root.pending !== ""
                    text: root.pending === "forget-hidden" ? I18n.t("Удалить все скрытые записи?", "Delete all concealed entries?")
                         : root.pending === "copyHidden" ? I18n.t("Скопировать скрытую запись?", "Copy concealed entry?")
                         : root.pending === "wipe" ? I18n.t("Удалить всё, включая ★?", "Delete all including ★?")
                                                 : I18n.t("Удалить старые без ★?", "Delete older unpinned?")
                    color: Theme.red
                    onTriggered: root.confirmPending()
                }

                ActionLabel {
                    visible: root.pending !== ""
                    text: I18n.t("Отмена", "Cancel")
                    onTriggered: root.pending = ""
                }

                Text {
                    text: "󰅖"
                    color: closeArea.containsMouse ? Theme.red : Theme.overlay
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((16) * FontConfig.scale)
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                    MouseArea {
                        id: closeArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.dismiss()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: 8
                color: Theme.chipFill

                TextField {
                    id: searchField
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    placeholderText: I18n.t("Поиск...", "Search…")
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
                            if (root.pending) root.pending = ""
                            else if (root.imageId) root.resetPreview()
                            else root.dismiss()
                            event.accepted = true
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(10 * FontConfig.scale)
                    elide: Text.ElideRight
                    text: I18n.t("↑↓ выбор · Enter копировать · Ctrl+P миниатюра", "↑↓ select · Enter copy · Ctrl+P preview")
                }
                ActionLabel {
                    visible: root.pending === "" && root.items.some(it => it.hidden)
                    text: I18n.t("Удалить скрытые…", "Forget concealed…")
                    onTriggered: root.pending = "forget-hidden"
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
                ActionLabel { text: I18n.t("Скрыть", "Hide"); onTriggered: root.resetPreview() }
            }
            Flickable {
                id: itemsList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: itemsWrap.height + 8

                Item {
                    id: itemsWrap
                    width: parent.width
                    height: itemsGrid.tileRows * itemsGrid.tileH + Math.max(0, itemsGrid.tileRows - 1) * 10

                    GridLayout {
                        id: itemsGrid
                        anchors.top: parent.top
                        width: parent.width
                        readonly property int tileW: Math.max(1, Math.min(width, Math.round(178 * Theme.popupWidthScale)))
                        readonly property int tileH: Math.round(82 * Theme.popupWidthScale)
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

                                Layout.alignment: Qt.AlignHCenter
                                Layout.fillWidth: true
                                Layout.preferredHeight: itemsGrid.tileH
                                radius: Theme.tileRadius
                                color: Theme.emphasis(false, false, hoverArea.containsMouse)
                                border.color: root.selected === index ? Theme.accent : Theme.glassBorder
                                border.width: 1

                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                ActionLabel {
                                    z: 2
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.margins: 7
                                    visible: !clipTile.modelData.hidden
                                    text: clipTile.modelData.pinned ? "★" : "☆"
                                    color: clipTile.modelData.pinned ? Theme.accent : Theme.fgMuted
                                    font.pixelSize: Math.round(15 * FontConfig.scale)
                                    onTriggered: root.refresh("toggle", clipTile.modelData.id)
                                }

                                ActionLabel {
                                    z: 2
                                    visible: clipTile.modelData.kind === "image" && !clipTile.modelData.hidden
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 7
                                    text: I18n.t("Миниатюра", "Preview")
                                    onTriggered: root.showPreview(clipTile.modelData)
                                }

                                Text {
                                    id: deleteGlyph
                                    z: 2
                                    anchors.left: parent.left
                                    anchors.leftMargin: Math.round(36 * Theme.popupWidthScale)
                                    anchors.top: parent.top
                                    anchors.topMargin: 6
                                    text: "󰆴"
                                    color: deleteArea.containsMouse ? Theme.red : (hoverArea.containsMouse ? Theme.accentInk : Theme.overlay)
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((14) * FontConfig.scale)
                                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                                    MouseArea {
                                        id: deleteArea
                                        anchors.fill: parent
                                        anchors.margins: -6
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.refresh("delete", clipTile.modelData.id)
                                    }
                                }

                                Text {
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
                    anchors.centerIn: parent
                    visible: root.filteredItems.length === 0
                    maxWidth: 300
                    icon: "󰅇"
                    title: root.failed ? I18n.t("Ошибка истории", "History unavailable") : root.searchText === "" ? I18n.t("История пуста", "History is empty") : I18n.t("Ничего не найдено", "No results")
                    hint: root.failed ? I18n.t("Проверьте cliphist", "Check cliphist") : root.searchText === "" ? I18n.t("Скопируйте что-нибудь — записи появятся здесь", "Copy something to see it here") : I18n.t("Измените запрос или очистите поиск", "Change or clear your search")
                }
            }
        }
    }
}
