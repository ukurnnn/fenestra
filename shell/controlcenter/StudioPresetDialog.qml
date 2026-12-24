pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import ".."

// A recipe contains appearance choices only, never paths, commands or desktop state.
Popup {
    id: dialog
    required property var cc
    // With an inline shelf, list/load are page actions; save/import still
    // require the explicit popup. The same validated backend serves both.
    property bool inlineShelf: false
    property var names: []
    property var entries: []
    property bool refreshing: false
    property string folder: ""
    property string message: ""
    property bool error: false
    property string operation: ""
    readonly property bool busy: worker.running
    property int generation: 0
    property int requestGeneration: 0

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(474 * Theme.popupWidthScale, parent ? Math.max(1, parent.width - 24) : 474)
    height: Math.min(form.implicitHeight + 2 * padding,
                     parent ? Math.max(1, parent.height - 24) : 480)
    padding: 16
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    enter: Transition {}
    exit: Transition {}
    background: Rectangle { radius: Theme.popupRadius; color: Theme.bg; border.color: Theme.overlay }

    function recipe() {
        // A named scheme applied before opening Studio can be exported too,
        // but only if it still has exactly the fixed Studio swatches. Never
        // mislabel a generated Matugen palette as a built-in variant.
        let id = Theme.studioDraft?.preset?.id || ""
        if (!id) {
            const current = cc.studioPalettes.find(p => cc.presetFamilyId(p.id) === cc.activeColorPreset
                && p.mode === cc.colorMode && Object.keys(p.palette).every(key =>
                    String(p.palette[key]).toLowerCase() === String(Theme.matugenColors[key] || "").toLowerCase()))
            id = current?.id || ""
        }
        return { kind: "fenestra.theme-studio", version: 1, style: Theme.renderStyle,
                 font: FontConfig.family, scale: FontConfig.scale, palette: id }
    }
    function refresh() {
        if (!cc.studioEditable) return
        if (worker.running) { refreshing = true; return }
        refreshing = false
        run("list", [])
    }
    function run(action, args) {
        if ((!visible && !(inlineShelf && (action === "list" || action === "load")))
                || worker.running || !cc.studioEditable) return
        requestGeneration = generation
        operation = action
        message = ""
        error = false
        worker.command = ["python3", "-B", cc.repoDir + "/tools/studio_preset.py", action].concat(args || [])
        worker.running = true
    }
    function finish(code, raw) {
        if ((!visible && !inlineShelf) || !cc.studioEditable) return
        if (requestGeneration !== generation) { Qt.callLater(dialog.refresh); return }
        if (refreshing) Qt.callLater(dialog.refresh)
        let result = null
        if (!code) {
            try { result = JSON.parse(raw) } catch (_) { code = 5 }
        }
        if (code || !result) {
            error = true
            message = code === 3 ? I18n.t("Имя уже занято. Выберите другое.", "That name exists. Choose another.")
                : code === 4 ? I18n.t("Файл не найден.", "File not found.")
                : code === 2 && operation === "save" ? I18n.t("Имя: 1–64 символа, без слешей. Начните с буквы или цифры.", "Use 1–64 characters, no slashes. Start with a letter or digit.")
                : code === 2 ? I18n.t("Это не поддерживаемый пресет Студии. Проверьте путь и формат.", "Not a supported Studio preset. Check the path and format.")
                : I18n.t("Не удалось прочитать или записать файл.", "Could not read or write the file.")
            return
        }
        if (result.names) names = result.names
        if (result.entries) entries = result.entries
        if (result.folder) folder = result.folder
        if (result.path) {
            message = I18n.t("Экспортирован файл: ", "Exported file: ") + result.path
            picker.currentIndex = names.indexOf(input.text.trim())
        }
        if (result.preset) {
            const p = result.preset
            if (!FontConfig.isValidFamily(p.font) || (p.palette && !cc.studioPalettes.some(x => x.id === p.palette))) {
                error = true
                message = I18n.t("Эта версия Studio не поддерживает пресет.", "This Studio version does not support this preset.")
                return
            }
            cc.stageStudioPreview({ style: p.style, font: p.font, fontScale: p.scale, presetId: p.palette })
            close()
        }
    }

    onAboutToHide: generation++
    onOpened: {
        if (!inlineShelf) {
            folder = ""
            names = []
            entries = []
        }
        message = ""
        error = false
        input.text = ""
        input.forceActiveFocus()
        refresh()
    }
    Connections {
        target: dialog.cc
        function onVisibleChanged() {
            if (!dialog.cc.visible) { dialog.generation++; dialog.close() }
        }
        function onCurrentPageChanged() {
            if (dialog.cc.currentPage !== "studio") { dialog.generation++; dialog.close() }
        }
    }
    Process {
        id: worker
        stdout: StdioCollector { id: reply }
        onExited: (code, status) => dialog.finish(code, reply.text)
    }

    contentItem: PopupFormViewport {
        contentHeight: form.implicitHeight
        ColumnLayout {
            id: form
            width: parent.width
            spacing: 9
            Label {
                Layout.fillWidth: true
                text: inlineShelf ? I18n.t("Сохранить или импортировать тему", "Save or import a theme")
                    : I18n.t("Мои пресеты оформления", "My appearance presets")
                color: Theme.fg
                font.bold: true
                font.pixelSize: Math.round(16 * FontConfig.scale)
                wrapMode: Text.Wrap
            }
            Label {
                Layout.fillWidth: true
                text: I18n.t("Сохраняются стиль, шрифт, масштаб и выбранная встроенная палитра. Цвета из обоев остаются текущими.", "Saves style, font, scale and a selected built-in palette. Wallpaper colors remain current.")
                color: Theme.fgMuted
                font.pixelSize: Math.round(12 * FontConfig.scale)
                wrapMode: Text.Wrap
            }
            RowLayout {
                Layout.fillWidth: true
                visible: !dialog.inlineShelf && dialog.names.length > 0
                ComboBox {
                    id: picker
                    Layout.fillWidth: true
                    model: dialog.names
                    Accessible.name: I18n.t("Сохранённые пресеты", "Saved presets")
                }
                Button {
                    text: I18n.t("Примерить", "Preview")
                    enabled: !worker.running && picker.currentIndex >= 0
                    onClicked: dialog.run("load", [picker.currentText])
                }
            }
            TextField {
                id: input
                Layout.fillWidth: true
                maximumLength: 4096
                placeholderText: I18n.t("Новое имя или абсолютный путь к JSON", "New name or full path to JSON")
                Accessible.name: placeholderText
                selectByMouse: true
                onAccepted: if (submit.enabled) submit.clicked()
            }
            Label {
                Layout.fillWidth: true
                visible: dialog.folder !== "" || dialog.message !== ""
                text: dialog.message || I18n.t("Файлы для обмена: ", "Shareable files: ") + dialog.folder
                color: dialog.error ? Theme.red : Theme.fgMuted
                font.pixelSize: Math.round(11 * FontConfig.scale)
                wrapMode: Text.WrapAnywhere
            }
            RowLayout {
                Layout.fillWidth: true
                Button {
                    id: submit
                    Layout.fillWidth: true
                    readonly property bool importing: /^(\/|~\/)/.test(input.text.trim())
                    text: importing ? I18n.t("Предпросмотр файла", "Preview file") : I18n.t("Сохранить в файл", "Save to file")
                    enabled: !worker.running && input.text.trim().length > 0
                    onClicked: dialog.run(importing ? "import" : "save", importing ? [input.text.trim()]
                        : [input.text.trim(), JSON.stringify(dialog.recipe())])
                }
                Button { text: I18n.t("Закрыть", "Close"); onClicked: dialog.close() }
            }
        }
    }
}
