pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "wallpapers" as Wallpapers

// A deliberately modal chooser, like the launcher. The full-screen input
// surface exists only while choosing; the closing animation has no input mask.
PanelWindow {
    id: root
    visible: false
    color: "transparent"
    exclusiveZone: 0
    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.visible && !root.closing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "fenestra-wallpaper-picker"
    mask: Region { item: root.visible && !root.closing ? inputLayer : null }
    NativePanelBackdrop {
        id: nativeBackdrop
        host: root
        target: panel
        cornerRadius: panel.radius
        presenting: reveal.progress > 0
    }
    BackgroundEffect.blurRegion: Region {
        item: root.visible && Theme.glassEnabled && Theme.glassBlur && !nativeBackdrop.layerRequested && reveal.progress > 0 ? panel : null
        radius: panel.radius
    }

    readonly property string repoDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, ""))
    property string paletteMode: "dark"
    property string invokedOutput: ""
    property string directory: ""
    property string currentPath: ""
    property string backend: ""
    property var items: []
    property string selectedPath: ""
    readonly property var selectedItem: items.find(wallpaper => wallpaper.path === selectedPath) ?? null
    property var palette: null
    property bool previewLoading: false
    property bool favoritesOnly: false
    property alias query: search.text
    property bool closing: false
    property string errorText: ""
    property string noteText: ""
    property bool folderEditing: false
    property bool compactPreview: false
    property bool listingTruncated: false
    property bool directoryMissing: false
    property int viewRevision: 0
    property string jobAction: ""
    property string jobPath: ""
    property int jobRevision: -1
    readonly property bool busy: jobAction !== ""
    property bool previewRunning: false
    property string previewPath: ""
    property string previewMode: ""
    property int previewRevision: -1
    property string transition: "fade"
    readonly property var transitions: ["fade", "grow", "wave", "none"]
    readonly property bool narrow: panel.width < 790 * FontConfig.scale
    readonly property bool smallToolbar: panel.width < 650 * FontConfig.scale
    readonly property bool tinyFooter: narrow
    readonly property bool shortPanel: panel.height < 500 * FontConfig.scale
    readonly property bool canApply: !!selectedItem && !!backend && selectedPath !== currentPath && !busy && !closing

    function transitionLabel(): string {
        switch (transition) {
        case "grow": return I18n.t("Рост", "Grow")
        case "wave": return I18n.t("Волна", "Wave")
        case "none": return I18n.t("Без эффекта", "None")
        default: return I18n.t("Затухание", "Fade")
        }
    }
    function cycleTransition() {
        transition = transitions[(transitions.indexOf(transition) + 1) % transitions.length]
    }
    function openOn(output) {
        if (!output) return
        if (visible && !closing) return
        // The output belongs to the invocation, not to subsequent focus changes.
        if (closing) visible = false
        screen = output
        invokedOutput = output.name || ""
        visible = true
    }
    function dismiss() {
        if (!visible || closing) return
        closing = true
        previewDelay.stop()
        // An open+close in one event-loop turn can leave progress at zero.
        // In that case the animation emits no progress change to unmap us.
        finishExit()
    }
    function finishExit() {
        if (closing && (!Theme.motionEnabled || reveal.progress === 0)) visible = false
    }
    function toggleOn(output) {
        if (visible && !closing) dismiss()
        else openOn(output)
    }
    function onEscape() {
        if (folderEditing) {
            folderEditing = false
            search.forceActiveFocus()
        } else if (narrow && compactPreview) {
            compactPreview = false
            search.forceActiveFocus()
        } else dismiss()
    }
    function rebuildSelection() {
        if (!visible || closing) return
        const matching = gallery.filteredItems
        if (!matching.some(wallpaper => wallpaper.path === selectedPath)) {
            const first = matching.find(wallpaper => wallpaper.current) ?? matching[0] ?? null
            select(first?.path ?? "")
        }
    }
    function select(path: string) {
        const next = path && items.some(wallpaper => wallpaper.path === path) ? path : ""
        if (selectedPath !== next) selectedPath = next
    }
    function requestPreview() {
        previewDelay.stop()
        palette = null
        previewLoading = visible && !closing && selectedPath !== ""
        if (previewLoading) previewDelay.restart()
    }
    function startPreview() {
        if (!visible || closing || !selectedPath.length || previewRunning) return
        previewPath = selectedPath
        previewMode = paletteMode === "light" ? "light" : "dark"
        previewRevision = viewRevision
        previewRunning = true
        let args = ["python3", "-I", "-B", "-S", repoDir + "/tools/wallpaper-picker.py", "preview",
                    "--path", previewPath, "--mode", previewMode]
        if (directory) args.push("--directory", directory)
        previewProc.command = args
        previewProc.running = true
    }
    function finishPreview(code: int, output: string) {
        previewRunning = false
        if (!visible || closing || !selectedPath.length) return
        const mode = paletteMode === "light" ? "light" : "dark"
        if (previewRevision !== viewRevision || previewPath !== selectedPath || previewMode !== mode) {
            previewDelay.restart()
            return
        }
        previewLoading = false
        if (code !== 0) return
        try {
            const reply = JSON.parse(output)
            if (reply.path === selectedPath && reply.mode === mode && reply.palette && typeof reply.palette === "object")
                palette = reply.palette
        } catch (_) { palette = null }
    }
    function command(action: string, path: string, requestedDirectory: string): bool {
        if (!visible || closing || busy) return false
        if ((action === "favorite" || action === "apply") && !items.some(wallpaper => wallpaper.path === path)) return false
        if (action === "apply") {
            if (!backend || !invokedOutput || !Quickshell.screens.some(output => output.name === invokedOutput)) {
                errorText = I18n.t("Экран или фоновый сервис недоступны.", "The output or wallpaper service is unavailable.")
                return false
            }
            if (path === currentPath) return false
        }
        errorText = ""
        noteText = ""
        jobAction = action
        jobPath = path
        jobRevision = viewRevision
        let args = ["python3", "-I", "-B", "-S", repoDir + "/tools/wallpaper-picker.py", action]
        if (path) args.push("--path", path)
        if (requestedDirectory) args.push("--directory", requestedDirectory)
        if (invokedOutput) args.push("--output", invokedOutput)
        if (action === "apply") args.push("--transition", transition)
        pickerProc.command = args
        pickerProc.running = true
        return true
    }
    function refresh() { command("list", "", "") }
    function toggleFavorite(path: string) { command("favorite", path, directory) }
    function apply(path: string) { command("apply", path, directory) }
    function openFolder() {
        folderField.text = directory
        folderEditing = true
        Qt.callLater(() => { folderField.forceActiveFocus(); folderField.selectAll() })
    }
    function changeDirectory() {
        const path = folderField.text.trim()
        if (path) command("directory", "", path)
    }
    function finishCommand(code: int, output: string) {
        const action = jobAction
        const path = jobPath
        const revision = jobRevision
        jobAction = ""
        jobPath = ""
        if (!visible || closing) return
        if (revision !== viewRevision) {
            Qt.callLater(refresh)
            return
        }
        let reply = null
        try { reply = JSON.parse(output) } catch (_) {}
        if (code !== 0 || !reply || reply.ok === false) {
            errorText = reply?.error ? String(reply.error) : I18n.t("Не удалось выполнить операцию.", "The wallpaper operation failed.")
            return
        }
        if (action === "apply") {
            if (reply.ok !== true) {
                errorText = I18n.t("Фоновый сервис не подтвердил действие.", "The wallpaper service did not confirm the action.")
                return
            }
            currentPath = String(reply.current || reply.path || path)
            items = items.map(wallpaper => Object.assign({}, wallpaper, {current: wallpaper.path === currentPath}))
            noteText = I18n.t("Обои применены", "Wallpaper applied")
            // Success is visible for this invocation; no delayed preview writes.
            dismiss()
            return
        }
        if (!Array.isArray(reply.items)) {
            errorText = I18n.t("Некорректный список обоев.", "Invalid wallpaper listing.")
            return
        }
        directory = String(reply.directory ?? "")
        currentPath = String(reply.current ?? "")
        backend = String(reply.backend ?? "")
        directoryMissing = reply.directoryMissing === true
        listingTruncated = reply.truncated === true
        items = reply.items.filter(item => item && typeof item.path === "string" && typeof item.uri === "string")
        if (action === "directory") {
            folderEditing = false
            search.clear()
            favoritesOnly = false
            search.forceActiveFocus()
        }
        Qt.callLater(rebuildSelection)
    }

    onSelectedPathChanged: requestPreview()
    onPaletteModeChanged: requestPreview()
    onFavoritesOnlyChanged: Qt.callLater(rebuildSelection)
    onNarrowChanged: if (!narrow) compactPreview = false
    onVisibleChanged: {
        viewRevision++
        if (visible) {
            closing = false
            search.clear()
            favoritesOnly = false
            compactPreview = false
            folderEditing = false
            errorText = ""
            noteText = ""
            if (!busy) refresh()
            Qt.callLater(() => search.forceActiveFocus())
        } else {
            closing = false
            folderEditing = false
            previewDelay.stop()
            items = []
            selectedPath = ""
            palette = null
            previewLoading = false
            directory = ""
            currentPath = ""
            backend = ""
            directoryMissing = false
            listingTruncated = false
        }
    }
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.visible && !Quickshell.screens.some(output => output.name === root.invokedOutput)) root.visible = false
        }
    }
    Connections {
        target: root.contentItem.Window.window
        function onActiveChanged() {
            const win = root.contentItem.Window.window
            if (root.visible && !root.closing && win?.active && (!win.activeFocusItem || win.activeFocusItem === win.contentItem))
                search.forceActiveFocus()
        }
    }
    Timer { id: previewDelay; interval: 190; onTriggered: root.startPreview() }
    Process {
        id: pickerProc
        stdout: StdioCollector { id: pickerReply }
        onExited: (code, _status) => root.finishCommand(code, pickerReply.text)
    }
    Process {
        id: previewProc
        stdout: StdioCollector { id: previewReply }
        onExited: (code, _status) => root.finishPreview(code, previewReply.text)
    }
    PopupReveal {
        id: reveal
        shown: root.visible && !root.closing
        animateExit: true
        // Preserve the gallery's deliberate pacing at standard 1× while
        // respecting every profile, speed, and reduced-motion preference.
        enterDuration: Theme.motionDuration(320)
        exitDuration: Theme.motionDuration(180)
        onProgressChanged: if (progress === 0 && root.closing) Qt.callLater(root.finishExit)
    }
    contentItem.Keys.onEscapePressed: event => { root.onEscape(); event.accepted = true }

    component ActionButton: Button {
        id: button
        property bool selected: false
        property bool primary: false
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
        font.weight: Font.DemiBold
        padding: Math.round((root.shortPanel ? 7 : 10) * FontConfig.scale)
        activeFocusOnTab: true
        hoverEnabled: true
        implicitHeight: Math.round((root.shortPanel ? 30 : 38) * FontConfig.scale)
        implicitWidth: Math.max(implicitHeight, contentItem.implicitWidth + 2 * padding)
        opacity: enabled ? 1 : 0.45
        contentItem: Text {
            text: button.text
            font: button.font
            color: button.primary ? Theme.readableInk(Theme.bg, Theme.accent) : button.selected ? Theme.accent : Theme.fg
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            radius: Math.min(height / 2, Theme.materialActive ? height / 2 : 12 * FontConfig.scale)
            color: button.primary ? (button.down ? Theme.accent2 : Theme.accent)
                : button.selected ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, .15)
                : button.hovered || button.down ? Theme.chipFillHover : Theme.chipFill
            border.width: button.activeFocus ? 2 : 1
            border.color: button.activeFocus || button.selected ? Theme.accent : Theme.glassBorder
            Behavior on color { enabled: Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }
        }
        scale: down && Theme.motionEnabled ? .96 : 1
        Behavior on scale { enabled: Theme.motionEnabled; NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic } }
    }
    component SearchBox: TextField {
        id: field
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
        color: Theme.glassPanelInk
        placeholderTextColor: Theme.fgMuted
        selectByMouse: true
        leftPadding: Math.round(13 * FontConfig.scale)
        rightPadding: leftPadding
        implicitHeight: Math.round((root.shortPanel ? 34 : 40) * FontConfig.scale)
        background: Rectangle {
            radius: Math.min(height / 2, Theme.materialActive ? height / 2 : 12 * FontConfig.scale)
            color: Theme.chipFill
            border.width: field.activeFocus ? 2 : 1
            border.color: field.activeFocus ? Theme.accent : Theme.glassBorder
            Behavior on border.color { enabled: Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }
        }
    }

    FocusScope {
        id: inputLayer
        anchors.fill: parent
        enabled: !root.closing
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.onEscape(); event.accepted = true; return
            }
            if (event.modifiers & Qt.ControlModifier) {
                if (event.key === Qt.Key_F) { search.forceActiveFocus(); search.selectAll(); event.accepted = true }
                else if (event.key === Qt.Key_D && root.selectedItem) { root.toggleFavorite(root.selectedPath); event.accepted = true }
                return
            }
            if (!root.folderEditing && !(root.narrow && root.compactPreview)) {
                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && root.canApply) {
                    root.apply(root.selectedPath); event.accepted = true
                } else event.accepted = gallery.moveSelection(event.key)
            }
        }
        Rectangle {
            anchors.fill: parent
            // Leave the optical backdrop untouched in Glass; the older
            // modal veil remains identical for Classic and Material.
            color: Theme.glassEnabled ? "transparent" : "#54000000"
            opacity: reveal.progress
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.dismiss()
        }
        Rectangle {
            id: panel
            objectName: "wallpaperPanel"
            anchors.centerIn: parent
            width: Math.max(1, Math.min(parent.width - 24, 1320 * FontConfig.scale))
            height: Math.max(1, Math.min(parent.height - 24, 850 * FontConfig.scale))
            radius: Theme.materialActive ? 30 : Theme.popupRadius
            color: "transparent"
            opacity: nativeBackdrop.engaged ? 1 : reveal.progress
            scale: nativeBackdrop.requested ? 1 : 1 - (1 - reveal.progress) * .045
            transform: Translate { y: (1 - reveal.progress) * 24 }
            clip: true

            GlassSurface {
                anchors.fill: parent
                radius: panel.radius
                base: Theme.glassPanel
                readingSurface: true
                materialKind: "panel"
                compositorGlass: nativeBackdrop.engaged
                animateColor: true
                highlight: Theme.glassEnabled
            }
            // Consume clicks over the canvas, not through to the outside target.
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
            ColumnLayout {
                id: body
                opacity: nativeBackdrop.engaged ? reveal.progress : 1
                anchors.fill: parent
                anchors.margins: Math.round((root.shortPanel ? 8 : root.narrow ? 12 : 20) * FontConfig.scale)
                spacing: Math.round((root.shortPanel ? 6 : 10) * FontConfig.scale)

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(10 * FontConfig.scale)
                    Rectangle {
                        Layout.preferredWidth: Math.round((root.shortPanel ? 32 : 42) * FontConfig.scale)
                        Layout.preferredHeight: Layout.preferredWidth
                        radius: Theme.materialActive ? width / 2 : Math.round(14 * FontConfig.scale)
                        color: Theme.accent
                        Text {
                            anchors.centerIn: parent
                            text: "▧"
                            color: Theme.readableInk(Theme.bg, Theme.accent)
                            font.pixelSize: Math.round((root.shortPanel ? 19 : 25) * FontConfig.scale)
                            font.bold: true
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: "FENESTRA / WALLPAPER STUDIO"
                            color: Theme.glassPanelAccentInk
                            font.family: FontConfig.family
                            font.pixelSize: Math.round(8.5 * FontConfig.scale)
                            font.letterSpacing: 1.2
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: I18n.t("Коллекция обоев", "Wallpaper gallery")
                            color: Theme.glassPanelInk
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((root.shortPanel ? 16 : root.narrow ? 18 : 23) * FontConfig.scale)
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                    }
                    Text {
                        visible: !root.smallToolbar
                        text: root.invokedOutput + (root.backend ? "  ·  " + root.backend : "")
                        textFormat: Text.PlainText
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(10 * FontConfig.scale)
                        color: Theme.glassPanelMutedInk
                    }
                    ActionButton {
                        objectName: "wallpaperClose"
                        text: "×"
                        font.pixelSize: Math.round(19 * FontConfig.scale)
                        Accessible.name: I18n.t("Закрыть", "Close")
                        onClicked: root.dismiss()
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(6 * FontConfig.scale)
                    SearchBox {
                        id: search
                        objectName: "wallpaperSearch"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 40
                        placeholderText: I18n.t("Найти обои…", "Find wallpaper…")
                        Accessible.name: I18n.t("Поиск обоев", "Search wallpapers")
                        onTextChanged: Qt.callLater(root.rebuildSelection)
                        onAccepted: if (root.canApply) root.apply(root.selectedPath)
                        Keys.priority: Keys.BeforeItem
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                                if (root.narrow && root.compactPreview) root.compactPreview = false
                                event.accepted = gallery.moveSelection(event.key)
                            }
                        }
                    }
                    ActionButton {
                        objectName: "wallpaperFavorites"
                        text: root.smallToolbar ? "♥" : I18n.t("♥  Избранное", "♥  Favorites")
                        selected: root.favoritesOnly
                        Accessible.name: I18n.t("Только избранные", "Favorites only")
                        onClicked: root.favoritesOnly = !root.favoritesOnly
                    }
                    ActionButton {
                        objectName: "wallpaperFolder"
                        text: root.smallToolbar ? "▤" : I18n.t("▤  Папка", "▤  Folder")
                        selected: root.folderEditing
                        enabled: !root.busy
                        Accessible.name: I18n.t("Папка обоев", "Wallpaper folder")
                        onClicked: root.folderEditing ? root.onEscape() : root.openFolder()
                    }
                    ActionButton {
                        objectName: "wallpaperRefresh"
                        text: "↻"
                        enabled: !root.busy
                        Accessible.name: I18n.t("Обновить список", "Refresh wallpapers")
                        onClicked: root.refresh()
                    }
                }
                RowLayout {
                    visible: root.folderEditing
                    Layout.fillWidth: true
                    spacing: Math.round(6 * FontConfig.scale)
                    SearchBox {
                        objectName: "wallpaperFolderField"
                        id: folderField
                        Layout.fillWidth: true
                        Layout.minimumWidth: 40
                        placeholderText: "~/Pictures/Wallpapers"
                        Accessible.name: I18n.t("Путь к папке обоев", "Wallpaper folder path")
                        onAccepted: root.changeDirectory()
                    }
                    ActionButton {
                        text: I18n.t("Открыть", "Open")
                        enabled: folderField.text.trim() !== "" && !root.busy
                        primary: true
                        onClicked: root.changeDirectory()
                    }
                    ActionButton {
                        text: "×"
                        Accessible.name: I18n.t("Отмена", "Cancel")
                        onClicked: root.onEscape()
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: root.busy && !root.items.length ? I18n.t("Читаем коллекцию…", "Reading collection…")
                            : (gallery.visibleCount + " / " + root.items.length + "  ·  " + (root.directory || "—"))
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(10 * FontConfig.scale)
                        color: Theme.glassPanelMutedInk
                        textFormat: Text.PlainText
                        elide: Text.ElideMiddle
                    }
                    ActionButton {
                        visible: root.narrow && !!root.selectedItem
                        text: root.compactPreview ? I18n.t("Галерея", "Gallery") : I18n.t("Превью", "Preview")
                        selected: root.compactPreview
                        onClicked: root.compactPreview = !root.compactPreview
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 40
                    spacing: Math.round(15 * FontConfig.scale)
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        visible: !root.narrow || !root.compactPreview
                        Wallpapers.WallpaperGallery {
                            id: gallery
                            objectName: "wallpaperGallery"
                            anchors.fill: parent
                            items: root.items
                            selectedPath: root.selectedPath
                            query: search.text
                            favoritesOnly: root.favoritesOnly
                            busy: root.busy
                            onSelectRequested: path => { root.select(path); gallery.forceActiveFocus() }
                            onFilteredItemsChanged: Qt.callLater(root.rebuildSelection)
                            onFavoriteRequested: path => root.toggleFavorite(path)
                            onApplyRequested: path => root.apply(path)
                        }
                    }
                    Wallpapers.WallpaperPreview {
                        id: preview
                        objectName: "wallpaperPreview"
                        visible: !root.narrow || root.compactPreview
                        Layout.preferredWidth: root.narrow ? body.width : Math.round(350 * FontConfig.scale)
                        Layout.fillWidth: root.narrow
                        Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        wallpaper: root.selectedItem
                        palette: root.palette
                        loading: root.previewLoading
                        busy: root.busy
                        applyAvailable: !!root.backend
                        onApplyRequested: path => root.apply(path)
                        onFavoriteRequested: path => root.toggleFavorite(path)
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: !!root.errorText || !!root.noteText || root.listingTruncated || root.directoryMissing || (!root.backend && !root.busy)
                    text: root.errorText || root.noteText || (root.directoryMissing ? I18n.t("Папка не найдена. Выберите другую папку.", "Folder not found. Choose another folder.") : root.listingTruncated ? I18n.t("Показана часть коллекции.", "Showing part of the collection.")
                        : I18n.t("Фоновый сервис awww/swww не найден. Можно просматривать коллекцию.", "awww/swww is not responding. Browsing remains available."))
                    color: root.errorText ? Theme.red : Theme.fgMuted
                    textFormat: Text.PlainText
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(10 * FontConfig.scale)
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Theme.glassBorder
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(6 * FontConfig.scale)
                    Text {
                        Layout.fillWidth: true
                        visible: !root.tinyFooter
                        text: I18n.t("↑↓ Навигация  ·  Enter Применить  ·  Esc Закрыть", "↑↓ Navigate  ·  Enter Apply  ·  Esc Close")
                        color: Theme.glassPanelMutedInk
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(9 * FontConfig.scale)
                        elide: Text.ElideRight
                    }
                    Item { Layout.fillWidth: true; visible: root.tinyFooter }
                    ActionButton {
                        text: (root.smallToolbar ? "" : I18n.t("Переход: ", "Transition: ")) + root.transitionLabel() + " ↻"
                        enabled: !root.busy
                        Accessible.name: I18n.t("Тип перехода обоев", "Wallpaper transition type")
                        onClicked: root.cycleTransition()
                    }
                    ActionButton {
                        objectName: "wallpaperApply"
                        visible: root.narrow && !root.compactPreview
                        primary: true
                        text: I18n.t("Применить", "Apply")
                        enabled: root.canApply
                        onClicked: root.apply(root.selectedPath)
                    }
                }
            }
        }
    }
}
