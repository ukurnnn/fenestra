pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import ".."
import "../AutomationRules.js" as Rules

Flickable {
    id: automationPage
    anchors.fill: parent
    property var cc: null
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: body.implicitHeight
    readonly property bool opened: !!cc && cc.visible && cc.currentPage === "automation"
    readonly property var labels: [
        I18n.t("Приложение в фокусе", "Focused app"), I18n.t("Рабочий стол в фокусе", "Focused workspace"),
        I18n.t("Подключён монитор", "Connected monitor"), I18n.t("Время суток", "Time of day")]
    readonly property var effects: ["Classic", "Material UI", "Glass", I18n.t("Уменьшить движение", "Reduce motion"), I18n.t("Не беспокоить", "Do not disturb")]
    readonly property var placeholders: ["org.example.App", "work", "HDMI-A-1", "22:00-07:00"]
    property string notice: ""
    function message(code) {
        switch (code) {
        case "stale": return I18n.t("Правила изменились. Открой запись заново.", "Rules changed. Reopen this entry before editing.")
        case "duplicate": return I18n.t("Такое правило уже есть.", "This rule already exists.")
        case "limit": return I18n.t("Можно сохранить 16 правил. Удали ненужное.", "Up to 16 rules. Remove an unused rule first.")
        case "busy": return I18n.t("Настройки сохраняются. Попробуй ещё раз.", "Settings are busy. Try again.")
        case "invalid": return I18n.t("Некорректное правило или файл automation.json. Существующий файл не изменён.", "Invalid rule or automation.json. The existing file was left unchanged.")
        default: return I18n.t("Не удалось прочитать или сохранить настройки.", "Could not read or save settings.")
        }
    }
    function run(code) { notice = code === "pending" ? "" : message(code) }
    function describe(r) { return labels[Rules.triggers.indexOf(r.trigger)] + ": " + r.value + " → " + effects[Rules.actions.indexOf(r.action)] }
    function activeText() {
        const s = AutomationService
        if (s.forcedOff) return I18n.t("Сценарии отключены безопасным режимом.", "Scenarios are disabled by safe mode.")
        if (!s.ready) return s.errorCode ? message(s.errorCode) : I18n.t("Загрузка…", "Loading…")
        if (!s.config.enabled) return I18n.t("Сценарии выключены. Правила можно подготовить заранее.", "Scenarios are off. You can draft rules before enabling them.")
        if (s.paused) return I18n.t("На паузе до возобновления или перезапуска оболочки.", "Paused until resumed or the shell restarts.")
        const found = ["style", "motion", "quiet"].map(k => s.effective(k)).filter(Boolean)
        if (!found.length) return I18n.t("Нет активных эффектов. Действуют твои настройки.", "No effects active. Your own settings are in use.")
        return I18n.t("Сейчас: ", "Active now: ") + found.map(r => describe(r)).join(" · ")
    }

    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: automationPage
        groups: AutomationService.forcedOff ? [] : AutomationService.ready
            ? [[enableTile], ...(pauseTile.visible ? [[pauseTile]] : []), [addTile], rows]
            : [[retryTile]]
    }
    Connections {
        target: AutomationService
        function onStored(ok) {
            if (!automationPage.opened) return
            if (ok) { automationPage.notice = I18n.t("Сохранено.", "Saved."); editor.close() }
            else automationPage.notice = automationPage.message(AutomationService.errorCode)
        }
    }
    onOpenedChanged: {
        AutomationService.previewOpen = opened
        if (!opened) { editor.close(); notice = ""; contentY = 0 }
    }
    Component.onDestruction: AutomationService.previewOpen = false
    component Copy: Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: automationPage.cc?.labelInk ?? Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
    }
    component Tile: CCAction {
        id: tile
        width: parent.width
        height: Math.max(43, Math.round(48 * FontConfig.scale))
        keyboardFocused: automationPage.gridNavigation.focused && automationPage.gridNavigation.itemAt(automationPage.cc.contentFocusIndex) === tile
    }
    Column {
        id: body
        width: automationPage.width
        spacing: 9
        bottomPadding: 16
        Copy {
            font.bold: true
            text: I18n.t("Сценарии оболочки", "Shell scenarios")
            font.pixelSize: Math.round(16 * FontConfig.scale)
        }
        Copy { text: I18n.t("Правила временно меняют вид оболочки или приглушают уведомления. Когда условие исчезает, возвращаются твои настройки. Команды и приложения не запускаются.",
                            "Rules temporarily change shell appearance or quiet notifications. Your own settings return when the condition ends. No commands or apps are launched.") }
        Copy { text: automationPage.activeText(); font.bold: true }
        Copy { visible: text !== ""; text: automationPage.notice }
        Tile {
            id: retryTile
            kind: CCAction.Link
            visible: !AutomationService.forcedOff && !AutomationService.ready
            text: I18n.t("Перечитать файл", "Reload settings")
            enabled: !AutomationService.busy
            onClicked: AutomationService.requestRead()
        }
        Tile {
            id: enableTile
            kind: CCAction.Toggle
            objectName: "scenarioEnable"
            visible: AutomationService.ready && !AutomationService.forcedOff
            active: AutomationService.config.enabled
            enabled: !AutomationService.busy
            text: active ? I18n.t("Выключить сценарии", "Disable scenarios") : I18n.t("Включить сценарии", "Enable scenarios")
            onClicked: automationPage.run(AutomationService.setEnabled(!active))
        }
        Tile {
            id: pauseTile
            kind: CCAction.Toggle
            objectName: "scenarioPause"
            visible: enableTile.visible && AutomationService.config.enabled
            active: AutomationService.paused
            text: active ? I18n.t("Возобновить", "Resume for this session") : I18n.t("Пауза до перезапуска", "Pause for this session")
            onClicked: AutomationService.paused = !AutomationService.paused
        }
        Copy { visible: enableTile.visible; text: I18n.t("Для каждого эффекта побеждает первое подходящее правило. Ручной выбор отменяет текущий эффект, пока условие не сменится или оболочка не перезапустится.",
                                                          "For each effect the first matching rule wins. A manual choice overrides the current effect until its match changes or the shell restarts.") }
        Tile {
            id: addTile
            kind: CCAction.Primary
            objectName: "scenarioNew"
            visible: enableTile.visible
            enabled: !AutomationService.writing && AutomationService.config.rules.length < Rules.limit
            text: I18n.t("Добавить правило", "Add rule")
            onClicked: editor.begin(null)
        }
        Repeater {
            id: rows
            model: AutomationService.config.rules
            delegate: Tile {
                required property var modelData
                required property int index
                text: (index + 1) + ". " + automationPage.describe(modelData)
                subtext: modelData.enabled ? I18n.t("Включено · изменить", "Enabled · edit") : I18n.t("Выключено · изменить", "Disabled · edit")
                active: AutomationService.effective(Rules.channel(modelData.action))?.id === modelData.id
                onClicked: editor.begin(modelData)
            }
        }
    }

    QQC.Popup {
        id: editor
        objectName: "automationEditor"
        parent: QQC.Overlay.overlay
        anchors.centerIn: parent
        width: Math.max(1, Math.min(484 * Theme.popupWidthScale, parent ? parent.width - 24 : 484))
        height: Math.max(1, Math.min(Math.round(530 * Math.min(1.3, FontConfig.scale)), parent ? parent.height - 24 : 530))
        modal: true
        focus: true
        padding: 14
        closePolicy: QQC.Popup.CloseOnEscape | QQC.Popup.CloseOnPressOutside
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
        palette.window: Theme.bg
        palette.windowText: Theme.fg
        palette.base: Theme.surface
        palette.text: Theme.fg
        palette.button: Theme.surface1
        palette.buttonText: Theme.fg
        palette.highlight: Theme.accent
        palette.highlightedText: Theme.accentInk
        palette.placeholderText: Theme.fgMuted
        background: Rectangle { radius: Theme.popupRadius; color: Theme.bg; border.color: Theme.surface1 }

        property var original: null
        property bool removeConfirm: false
        readonly property string trigger: Rules.triggers[kind.currentIndex] || ""
        readonly property string action: Rules.actions[effect.currentIndex] || ""
        readonly property string value: field.text.trim()
        readonly property bool validDraft: Rules.validValue(trigger, value) && !!action
        readonly property int index: original ? AutomationService.config.rules.findIndex(r => r.id === original.id) : -1
        function begin(rule) {
            automationPage.notice = ""
            removeConfirm = false
            original = rule
            kind.currentIndex = rule ? Rules.triggers.indexOf(rule.trigger) : 0
            effect.currentIndex = rule ? Rules.actions.indexOf(rule.action) : 0
            field.text = rule?.value || ""
            enabledBox.checked = rule ? rule.enabled : true
            open()
        }
        function preview() {
            if (!validDraft) return trigger === "time"
                ? I18n.t("Введи два разных времени, например 22:00-07:00.", "Use two different times, e.g. 22:00-07:00.")
                : I18n.t("Нужно точное значение до 128 символов.", "Enter an exact value, up to 128 characters.")
            if (!enabledBox.checked) return I18n.t("Правило выключено и не применится.", "The disabled rule will not apply.")
            const ctx = AutomationService.context()
            const draft = {id: original?.id || "preview", enabled: true, trigger: trigger, value: value, action: action}
            if (!Rules.matches(draft, ctx)) return I18n.t("Сейчас условие не совпадает.", "The condition does not match now.")
            const rules = AutomationService.config.rules.slice()
            if (index >= 0) rules[index] = draft
            else rules.push(draft)
            return Rules.select(rules, ctx)[Rules.channel(action)]?.id === draft.id
                ? I18n.t("Условие совпало. Если сценарии включены, это правило победит по приоритету.", "Condition matches. This rule would win its priority group when scenarios are enabled.")
                : I18n.t("Условие совпало, но выше есть правило для того же эффекта.", "Condition matches but an earlier rule wins for this effect.")
        }
        onOpened: { scroll.contentY = 0; kind.forceActiveFocus() }
        contentItem: ColumnLayout {
            spacing: 8
            QQC.Label {
                Layout.fillWidth: true
                font.bold: true; wrapMode: Text.Wrap
                text: editor.original ? I18n.t("Редактор правила", "Edit rule") : I18n.t("Новое правило", "New rule")
            }
            PopupFormViewport {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: ruleForm.implicitHeight
                ColumnLayout {
                    id: ruleForm
                    width: scroll.width
                    spacing: 5
                    QQC.Label { text: I18n.t("Когда", "When"); font.bold: true }
                    QQC.ComboBox { id: kind; objectName: "scenarioTrigger"; Layout.fillWidth: true; model: automationPage.labels; Accessible.name: I18n.t("Условие", "Condition") }
                    QQC.TextField { id: field; objectName: "scenarioValue"; Layout.fillWidth: true; maximumLength: 128; selectByMouse: true; placeholderText: automationPage.placeholders[kind.currentIndex] || ""; Accessible.name: I18n.t("Точное значение", "Exact match value") }
                    QQC.Label { text: I18n.t("Временно применить", "Temporarily apply"); font.bold: true }
                    QQC.ComboBox { id: effect; objectName: "scenarioAction"; Layout.fillWidth: true; model: automationPage.effects; Accessible.name: I18n.t("Действие", "Action") }
                    QQC.CheckBox { id: enabledBox; objectName: "scenarioRuleEnabled"; text: I18n.t("Правило включено", "Rule enabled") }
                    QQC.Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: I18n.t("Предпросмотр: ", "Preview: ") + editor.preview(); textFormat: Text.PlainText }
                    RowLayout {
                        Layout.fillWidth: true; visible: !!editor.original
                        QQC.Button {
                            id: moveUpButton
                            text: I18n.t("Выше", "Move up"); enabled: editor.index > 0 && !AutomationService.busy
                            onClicked: automationPage.run(AutomationService.change(editor.original, "up"))
                        }
                        QQC.Button {
                            text: I18n.t("Ниже", "Move down"); enabled: editor.index >= 0 && editor.index < AutomationService.config.rules.length - 1 && !AutomationService.busy
                            onClicked: automationPage.run(AutomationService.change(editor.original, "down"))
                        }
                    }
                    QQC.Button {
                        visible: !!editor.original
                        text: editor.removeConfirm ? I18n.t("Да, удалить правило", "Confirm removal") : I18n.t("Удалить правило", "Remove rule")
                        enabled: !AutomationService.busy
                        onClicked: { if (editor.removeConfirm) automationPage.run(AutomationService.change(editor.original, "remove")); else editor.removeConfirm = true }
                    }
                    QQC.Label { Layout.fillWidth: true; visible: text !== ""; text: automationPage.notice; wrapMode: Text.Wrap; textFormat: Text.PlainText }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                QQC.Button { Layout.fillWidth: true; text: I18n.t("Отмена", "Cancel"); onClicked: editor.close() }
                QQC.Button {
                    id: saveRuleButton
                    objectName: "scenarioSave"
                    Layout.fillWidth: true
                    text: I18n.t("Сохранить", "Save")
                    enabled: editor.validDraft && !AutomationService.busy
                    onClicked: automationPage.run(AutomationService.saveRule(editor.original, editor.trigger, editor.value, editor.action, enabledBox.checked))
                }
            }
        }
    }
}
