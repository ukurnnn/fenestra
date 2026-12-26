pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import ".."

Flickable {
    id: profilePage
    property var cc: null
    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: body.implicitHeight
    readonly property bool opened: !!cc && cc.visible && cc.currentPage === "profiles"
    property string section: "profile"
    property var catalog: ({ profiles: [], sessions: [], apps: [], badRules: false })
    property string selectedKind: ""
    property string selectedName: ""
    property string form: ""
    property var preview: null
    property string notice: ""
    property int generation: 0
    property bool refreshNeeded: false
    readonly property bool busy: process.running
    readonly property bool rules: section === "rules"
    readonly property var presets: [
        { key: "work", label: I18n.t("Работа", "Work"), detail: I18n.t("Тихий режим · панель", "DND · full bar") },
        { key: "gaming", label: I18n.t("Игры", "Gaming"), detail: I18n.t("Тихий режим · монитор", "DND · stats") },
        { key: "night", label: I18n.t("Ночь", "Night"), detail: I18n.t("Расписание · без бликов", "Schedule · less glare") },
        { key: "battery", label: I18n.t("Батарея", "Battery"), detail: I18n.t("Classic · без секунд", "Classic · no seconds") }
    ]
    readonly property var sections: [
        { key: "profile", label: I18n.t("Профили", "Profiles") },
        { key: "session", label: I18n.t("Сессии", "Sessions") },
        { key: "rules", label: I18n.t("Правила", "Rules") }
    ]
    readonly property var stored: rules ? catalog.apps : section === "profile" ? catalog.profiles : catalog.sessions
    readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("../tools/profiles_ui.py")).replace(/^file:\/\//, ""))

    function resetInteraction() {
        generation++
        preview = null
        form = ""
        selectedName = ""
        selectedKind = ""
        notice = ""
        contentY = 0
    }
    function selectSection(key) {
        if (section !== key) { section = key; resetInteraction() }
    }
    function selectEntry(kind, name) {
        preview = null
        form = ""
        generation++
        selectedName = name
        selectedKind = kind
        notice = ""
        contentY = 0
        if (kind === "preset") run("preview", kind, name)
        else focusItem(reviewAction.visible ? reviewAction : removeAction)
    }
    function clearReview() {
        preview = null
        form = ""
        notice = ""
        focusItem(reviewAction.visible ? reviewAction : newButton)
    }
    function focusItem(item) {
        if (!cc || !item) return
        Qt.callLater(() => {
            if (!profilePage.opened || !item.visible) return
            // Return from text editing to the controller's arrow/Enter key handler.
            profilePage.cc.selectPage("profiles")
            profilePage.cc.navZone = "content"
            for (let n = 0; n < profilePage.gridNavigation.count; n++) {
                if (profilePage.gridNavigation.itemAt(n) === item) {
                    profilePage.cc.contentFocusIndex = n
                    break
                }
            }
        })
    }
    function beginForm(key) {
        selectedName = ""
        selectedKind = ""
        preview = null
        notice = ""
        generation++
        form = key
        nameField.text = ""
        pathField.text = ""
        contentY = 0
        Qt.callLater(() => nameField.forceActiveFocus())
    }
    function submitForm() {
        if (!formReady || busy) return
        run(form === "addRule" ? "rule-add" : form, rules ? "profile" : section,
            nameField.text.trim(), form === "import" ? pathField.text.trim() : "")
    }
    function run(action, kind, name, argument) {
        if (process.running) {
            if (action === "list") refreshNeeded = true
            return
        }
        process.operation = action
        process.stamp = generation
        process.command = ["/usr/bin/env", "python3", "-B", helper, action, "--",
                           kind || "profile", name || "", argument || ""]
        process.running = true
    }
    function requestReview() {
        if (selectedName) run("preview", selectedKind, selectedName)
    }
    function describeError(code) {
        switch (code) {
        case "exists": return I18n.t("Это имя занято. Исходная копия не перезаписана.", "That name is in use. The original was not overwritten.")
        case "name": return I18n.t("Имя: 1–32 символа a–z, 0–9, «-» и «_».", "Use 1–32 lowercase letters, digits, hyphens or underscores.")
        case "missing": return I18n.t("Файл не найден. Обновите список или проверьте путь.", "File not found. Refresh the list or check the path.")
        case "format": case "size": return I18n.t("Не удалось прочитать совместимый JSON-файл (до 2 МиБ).", "Expected a compatible JSON file, at most 2 MiB.")
        case "stale": return I18n.t("После просмотра данные изменились. Проверьте план ещё раз.", "Things changed since the preview. Review the plan again.")
        case "niri": // Older profile helpers.
        case "compositor": return I18n.t("Нет связи с композитором. Окна не перемещены.", "The compositor is unavailable. No windows were moved.")
        case "backend": return I18n.t("Расположение окон сохранено в другом композиторе.", "The window layout was saved under a different compositor.")
        case "partial": return I18n.t("Композитор прервал восстановление. Проверьте новый план.", "The compositor interrupted the restore. Review a new plan.")
        case "full": return I18n.t("Лимит записей достигнут. Удалите ненужную запись.", "The list is full. Remove an unused entry.")
        case "rules": return I18n.t("Не удалось прочитать файл правил. Он не изменён.", "The rules file could not be read and was left untouched.")
        default: return I18n.t("Операция не выполнена. Проверьте права доступа и наличие Python 3.", "Operation failed. Check permissions and that Python 3 is installed.")
        }
    }
    function receive(op, data) {
        if (data.error) {
            if (data.error === "stale" || data.error === "partial") preview = null
            notice = describeError(data.error)
            if (data.recovery) {
                notice += " · " + I18n.t("Перемещено: ", "Moved: ") + data.count +
                          " · " + I18n.t("Копия: ", "Recovery: ") + data.recovery
                refreshNeeded = true
            }
        } else if (op === "list") {
            catalog = data
        } else if (op === "preview") {
            preview = data
            form = ""
            contentY = 0
            focusItem(cancelButton)
        } else if (op === "export") {
            notice = I18n.t("Экспортировано: ", "Exported: ") + data.path
        } else {
            preview = null
            form = ""
            if (op === "save" || op === "import") {
                selectedName = data.name
                selectedKind = section
                notice = I18n.t("Сохранено: ", "Saved: ") + data.name
            } else if (op === "apply") {
                notice = I18n.t("Применено: ", "Applied: ") + data.count
                if (data.recovery) notice += " · " + I18n.t("Для отката: ", "To undo: ") + data.recovery
            } else {
                notice = op === "rule-add" ? I18n.t("Правило включено.", "Rule enabled.")
                                            : I18n.t("Запись удалена.", "Entry removed.")
                selectedName = ""
                selectedKind = ""
            }
            refreshNeeded = true
            focusItem(newButton)
        }
    }
    readonly property Process process: Process {
        property string operation
        property int stamp
        stdout: StdioCollector { id: output }
        onExited: (code, status) => {
            if (profilePage.opened && stamp === profilePage.generation) {
                try {
                    if (code !== 0 || status !== 0) throw new Error("helper")
                    profilePage.receive(operation, JSON.parse(output.text))
                } catch (_) { profilePage.notice = profilePage.describeError("io") }
            }
            if (profilePage.refreshNeeded && profilePage.opened) {
                profilePage.refreshNeeded = false
                Qt.callLater(() => profilePage.run("list"))
            }
        }
    }
    onOpenedChanged: {
        if (opened) run("list")
        else { refreshNeeded = false; resetInteraction() }
    }
    Component.onCompleted: if (opened) run("list")

    readonly property bool formReady: rules ? nameField.text.trim().length > 0
        : /^[a-z0-9][a-z0-9_-]{0,31}$/.test(nameField.text.trim())
            && (form !== "import" || pathField.text.trim().startsWith("/"))
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: profilePage
        groups: {
            let g = [sectionGrid]
            if (profilePage.preview || profilePage.form === "delete") {
                g.push(saveAction.visible ? [cancelButton, saveAction] : [cancelButton])
                if (profilePage.preview?.moves) g.push(moveList)
            }
            else if (profilePage.form) {
                g.push([nameField])
                if (pathField.visible) g.push([pathField])
                g.push([formCancel, formSave])
            } else {
                if (actionRow.visible) {
                    let a = []
                    if (reviewAction.visible) a.push(reviewAction)
                    if (exportAction.visible) a.push(exportAction)
                    if (removeAction.visible) a.push(removeAction)
                    g.push(a)
                }
                g.push(importButton.visible ? [newButton, importButton] : [newButton])
                if (presetGrid.visible) g.push(presetGrid)
                g.push(entryGrid)
            }
            return g
        }
    }

    component Label: Text {
        width: parent.width
        textFormat: Text.PlainText
        color: profilePage.cc?.labelInk ?? Theme.fg
        wrapMode: Text.Wrap
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
    }
    component ButtonTile: CCAction {
        id: tile
        enabled: !profilePage.busy
        keyboardFocused: profilePage.gridNavigation.focused &&
                         profilePage.gridNavigation.itemAt(profilePage.cc.contentFocusIndex) === tile
    }
    component Input: TextField {
        id: field
        width: parent.width
        height: Math.max(38, Math.round(38 * FontConfig.scale))
        property bool navFocus: profilePage.gridNavigation.focused &&
                                profilePage.gridNavigation.itemAt(profilePage.cc.contentFocusIndex) === field
        function activate() { forceActiveFocus() }
        selectByMouse: true
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
        color: profilePage.cc?.labelInk ?? Theme.fg
        placeholderTextColor: profilePage.cc?.detailInk ?? Theme.fgMuted
        background: Rectangle {
            radius: Theme.tileRadius
            color: Theme.chipFill
            border.width: field.activeFocus || field.navFocus ? Theme.focusWidth : 1
            border.color: field.activeFocus || field.navFocus ? Theme.accent : Theme.chipFillHover
        }
        Keys.onEscapePressed: event => { profilePage.clearReview(); event.accepted = true }
        Keys.onTabPressed: event => {
            if (field === nameField && pathField.visible) pathField.forceActiveFocus()
            else profilePage.focusItem(formSave)
            event.accepted = true
        }
    }

    Column {
        id: body
        width: profilePage.width
        spacing: 10
        bottomPadding: 16
        CCChoiceGrid {
            id: sectionGrid
            width: parent.width
            minTileWidth: Math.round(86 * FontConfig.scale)
            maxColumns: 3
            tileHeight: Math.round(42 * FontConfig.scale)
            model: profilePage.sections
            tileDelegate: ButtonTile {
                kind: CCAction.Choice
                required property var modelData
                Layout.preferredWidth: sectionGrid.tileWidth
                Layout.preferredHeight: sectionGrid.tileHeight
                text: modelData.label
                active: modelData.key === profilePage.section
                onClicked: profilePage.selectSection(modelData.key)
            }
        }
        Label {
            text: profilePage.rules ? I18n.t("Скрывайте док, пока сфокусировано указанное приложение. При смене окна док вернётся к вашей настройке.",
                                      "Hide the dock while a matching app has focus. Changing focus restores your own dock setting.")
                : profilePage.section === "session" ? I18n.t("Сохраните расположение открытых окон по рабочим столам. Восстановление не запускает и не закрывает приложения.",
                     "Save which workspace each open window occupies. Restoring never starts or closes an app.")
                : I18n.t("Профиль объединяет настройки темы, панели, дока, виджетов и других компонентов. Обои и конфигурация композитора не меняются.",
                        "A profile groups your theme, bar, dock, widget and other shell settings. Wallpaper and compositor configuration stay unchanged.")
        }
        Label {
            visible: profilePage.notice !== "" || profilePage.busy || (profilePage.rules && profilePage.catalog.badRules)
            text: profilePage.busy ? I18n.t("Читаю данные…", "Working…") : profilePage.notice ||
                               profilePage.describeError("rules")
            color: profilePage.cc?.detailInk ?? Theme.fgMuted
        }
        Label {
            visible: profilePage.selectedName !== ""
            font.bold: true
            text: (profilePage.form === "delete" ? I18n.t("Удалить: ", "Remove: ")
                : profilePage.preview ? I18n.t("Предпросмотр: ", "Preview: ")
                : I18n.t("Выбрано: ", "Selected: ")) + profilePage.selectedName
        }
        Label {
            visible: !!profilePage.preview || profilePage.form === "delete"
            text: {
                if (profilePage.form === "delete") return profilePage.rules
                    ? I18n.t("Удалить правило и перестать скрывать док для этого приложения?", "Remove this rule and stop hiding the dock for this app?")
                    : I18n.t("Удалить эту сохранённую копию? Текущие настройки и окна останутся без изменений.", "Delete this saved copy? Current settings and windows will not change.")
                if (!profilePage.preview) return ""
                if (profilePage.preview.count === 0) return profilePage.section === "session"
                    ? I18n.t("Нет безопасных перемещений: окна уже на месте или нет однозначных совпадений.", "No safe moves: windows are already placed or no unambiguous matches were found.")
                    : I18n.t("Настройки уже совпадают.", "Settings already match.")
                if (profilePage.section === "session") return I18n.t("Перемещения окон: ", "Window moves: ") + profilePage.preview.count
                return I18n.t("Изменятся файлы настроек: ", "Settings files to change: ") + profilePage.preview.files.join(", ")
            }
        }
        Row {
            width: parent.width; spacing: 8
            visible: !!profilePage.preview || profilePage.form === "delete"
            ButtonTile {
                id: cancelButton
                kind: CCAction.Link
                width: saveAction.visible ? (parent.width - 8) / 2 : parent.width
                height: Math.round(44 * FontConfig.scale)
                text: I18n.t("Назад", "Back")
                onClicked: profilePage.clearReview()
            }
            ButtonTile {
                id: saveAction
                kind: CCAction.Primary
                visible: profilePage.form === "delete" || (profilePage.preview?.count ?? 0) > 0
                width: (parent.width - 8) / 2; height: cancelButton.height
                text: profilePage.form === "delete" ? I18n.t("Да, удалить", "Yes, remove")
                    : profilePage.section === "session" ? I18n.t("Переместить окна", "Move windows") : I18n.t("Применить", "Apply")
                onClicked: {
                    if (profilePage.form === "delete") profilePage.run(profilePage.rules ? "rule-remove" : "delete",
                        profilePage.rules ? "profile" : profilePage.selectedKind, profilePage.selectedName)
                    else if (profilePage.preview) profilePage.run("apply", profilePage.selectedKind, profilePage.selectedName, profilePage.preview.token)
                }
            }
        }
        Repeater {
            id: moveList
            model: profilePage.preview?.moves ?? []
            delegate: Label {
                required property int index
                required property var modelData
                Accessible.role: Accessible.StaticText
                Accessible.name: text
                font.underline: profilePage.gridNavigation.isFocused(moveList, index)
                text: modelData.app + "  ·  " + (modelData.sourceName || "#" + modelData.source) +
                      " → " + (modelData.destName || "#" + modelData.dest)
                font.pixelSize: Math.round(11 * FontConfig.scale)
            }
        }
        Column {
            width: parent.width; spacing: 8
            visible: profilePage.form !== "" && profilePage.form !== "delete"
            Label {
                text: profilePage.rules ? I18n.t("Точный app_id приложения", "Exact application ID")
                    : I18n.t("Имя новой копии (a–z, 0–9, - и _)", "New copy name (a–z, 0–9, - and _)")
                font.bold: true
            }
            Input {
                id: nameField
                Accessible.name: profilePage.rules ? I18n.t("Идентификатор приложения", "Application ID") : I18n.t("Имя копии", "Copy name")
                maximumLength: profilePage.rules ? 200 : 32
                placeholderText: profilePage.rules ? "org.example.App" : "work-setup"
                onAccepted: if (pathField.visible) pathField.forceActiveFocus(); else profilePage.submitForm()
            }
            Input {
                id: pathField
                visible: profilePage.form === "import"
                Accessible.name: I18n.t("Полный путь к JSON-файлу", "Absolute JSON file path")
                placeholderText: I18n.t("/полный/путь/к/файлу.json", "/absolute/path/to/file.json")
                onAccepted: profilePage.submitForm()
            }
            Row {
                width: parent.width; spacing: 8
                ButtonTile {
                    id: formCancel
                    kind: CCAction.Link
                    width: (parent.width - 8) / 2; height: Math.round(44 * FontConfig.scale)
                    text: I18n.t("Отмена", "Cancel")
                    onClicked: profilePage.clearReview()
                }
                ButtonTile {
                    id: formSave
                    kind: CCAction.Primary
                    enabled: !profilePage.busy && profilePage.formReady
                    width: formCancel.width; height: formCancel.height
                    text: profilePage.rules ? I18n.t("Включить правило", "Enable rule") : I18n.t("Сохранить копию", "Save copy")
                    onClicked: profilePage.submitForm()
                }
            }
        }
        Row {
            id: actionRow
            visible: profilePage.selectedName !== "" && !profilePage.preview && !profilePage.form
            width: parent.width; spacing: 8
            readonly property int n: Number(reviewAction.visible) + Number(exportAction.visible) + Number(removeAction.visible)
            readonly property real buttonWidth: (width - 8 * Math.max(0, n - 1)) / Math.max(1, n)
            ButtonTile {
                id: reviewAction
                kind: CCAction.Primary
                visible: !profilePage.rules
                width: actionRow.buttonWidth; height: Math.round(48 * FontConfig.scale)
                text: I18n.t("Предпросмотр", "Preview")
                onClicked: profilePage.requestReview()
            }
            ButtonTile {
                id: exportAction
                visible: !profilePage.rules && profilePage.selectedKind !== "preset"
                width: actionRow.buttonWidth; height: reviewAction.height
                text: I18n.t("Экспорт JSON", "Export JSON")
                onClicked: profilePage.run("export", profilePage.section, profilePage.selectedName)
            }
            ButtonTile {
                id: removeAction
                kind: CCAction.Destructive
                visible: profilePage.selectedKind !== "preset"
                width: actionRow.buttonWidth; height: reviewAction.height
                text: I18n.t("Удалить…", "Remove…")
                onClicked: { profilePage.form = "delete"; profilePage.notice = ""; profilePage.focusItem(cancelButton) }
            }
        }
        Row {
            width: parent.width; spacing: 8
            visible: !profilePage.preview && !profilePage.form
            ButtonTile {
                id: newButton
                kind: CCAction.Primary
                width: profilePage.rules ? parent.width : (parent.width - 8) / 2
                height: Math.round(46 * FontConfig.scale)
                text: profilePage.rules ? I18n.t("+ Добавить правило", "+ Add rule")
                        : I18n.t("+ Сохранить текущее", "+ Save current")
                onClicked: profilePage.beginForm(profilePage.rules ? "addRule" : "save")
            }
            ButtonTile {
                id: importButton
                kind: CCAction.Link
                visible: !profilePage.rules
                width: newButton.width; height: newButton.height
                text: I18n.t("Импорт JSON…", "Import JSON…")
                onClicked: profilePage.beginForm("import")
            }
        }
        Label {
            visible: presetGrid.visible
            text: I18n.t("Быстрые профили", "Quick presets")
            font.bold: true
        }
        CCTileGrid {
            id: presetGrid
            objectName: "quick-profile-presets"
            visible: profilePage.section === "profile" && !profilePage.form && !profilePage.preview
            width: parent.width
            minTileWidth: Math.round(140 * FontConfig.scale)
            maxColumns: 4
            tileHeight: Math.round(64 * FontConfig.scale)
            model: profilePage.presets
            tileDelegate: ButtonTile {
                required property var modelData
                Layout.preferredWidth: presetGrid.tileWidth
                Layout.preferredHeight: presetGrid.tileHeight
                text: modelData.label
                subtext: modelData.detail
                subtextMaximumLineCount: 2
                active: profilePage.selectedKind === "preset" && profilePage.selectedName === modelData.key
                onClicked: profilePage.selectEntry("preset", modelData.key)
            }
        }
        Label {
            visible: !profilePage.form && !profilePage.preview
            text: (profilePage.rules ? I18n.t("Правила", "Rules") : I18n.t("Мои копии", "My copies")) + " · " + profilePage.stored.length
            font.bold: true
        }
        Label {
            visible: !profilePage.form && !profilePage.preview && !profilePage.stored.length
            text: profilePage.rules ? I18n.t("Нет правил. Док следует только ручной настройке.", "No rules. Only your manual dock setting applies.")
                             : I18n.t("Пока нет копий. Сохраните текущую или импортируйте JSON.", "No copies yet. Save the current state or import JSON.")
            color: profilePage.cc?.detailInk ?? Theme.fgMuted
        }
        CCTileGrid {
            id: entryGrid
            visible: !profilePage.form && !profilePage.preview
            width: parent.width
            maxColumns: 3
            minTileWidth: Math.round(136 * FontConfig.scale)
            tileHeight: Math.round(48 * FontConfig.scale)
            model: profilePage.stored
            tileDelegate: ButtonTile {
                id: entry
                required property string modelData
                Layout.preferredWidth: entryGrid.tileWidth
                Layout.preferredHeight: entryGrid.tileHeight
                // Do not feed imported app IDs to CCTile's AutoText renderer.
                text: ""
                Accessible.name: modelData
                active: profilePage.selectedName === modelData && profilePage.selectedKind === profilePage.section
                Text {
                    anchors.fill: parent; anchors.margins: 7
                    textFormat: Text.PlainText
                    text: entry.modelData
                    color: entry.ink
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(11 * FontConfig.scale)
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 2; elide: Text.ElideRight
                }
                onClicked: profilePage.selectEntry(profilePage.section, modelData)
            }
        }
    }
}
