pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

// Standard controls inside a modal focus scope: Escape closes; Tab/Backtab move
// through the editor independently of Control Center's page-navigation keys.
Popup {
    id: editor
    objectName: "notificationFocusEditor"
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.max(1, Math.min(484 * Theme.popupWidthScale, parent ? parent.width - 24 : 484))
    height: Math.max(1, Math.min(530, parent ? parent.height - 24 : 530))
    padding: 14
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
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

    readonly property var kinds: ["app", "workspace", "monitor", "bluetooth", "power"]
    readonly property var kindLabels: [I18n.t("Открыто приложение", "App is open"), I18n.t("Рабочее пространство в фокусе", "Workspace is focused"), I18n.t("Подключён монитор", "Display is attached"), I18n.t("Подключено Bluetooth-устройство", "Bluetooth device is connected"), I18n.t("Активен профиль питания", "Power profile is active")]
    readonly property var examples: [I18n.t("ID приложения, например org.example.Meeting", "App ID, e.g. org.example.Meeting"), I18n.t("Название пространства, например work", "Workspace name, e.g. work"), I18n.t("Имя выхода, например HDMI-A-1", "Output name, e.g. HDMI-A-1"), "AA:BB:CC:DD:EE:FF", "power-saver"]
    readonly property var actions: ["dnd", "private"]
    readonly property var actionLabels: [I18n.t("Включить DND", "Enable DND"), I18n.t("Скрывать содержимое баннеров", "Hide banner content")]
    property var editing: null
    property string status: ""

    function setForm(rule) {
        editing = rule
        condition.currentIndex = rule ? kinds.indexOf(rule.kind) : 0
        effect.currentIndex = rule ? actions.indexOf(rule.action) : 0
        valueField.text = rule ? rule.value : ""
        status = ""
        if (rule) { scroll.contentY = 0; valueField.forceActiveFocus() }
    }
    function submit() {
        const result = NotificationService.editRule(editing, kinds[condition.currentIndex], valueField.text,
                                                   actions[effect.currentIndex], editing ? editing.enabled : true)
        if (result === "ok") setForm(null)
        else if (result === "duplicate") status = I18n.t("Такое правило уже есть.", "That rule already exists.")
        else if (result === "limit") status = I18n.t("Достигнут предел: ", "Rule limit: ") + NotificationService.focusLimit
        else if (result === "missing") { setForm(null); status = I18n.t("Правило уже удалено.", "This rule was removed.") }
        else status = I18n.t("Нужно точное значение до 128 символов; для Bluetooth нужен MAC.", "Enter an exact value up to 128 characters; Bluetooth needs a MAC address.")
    }
    onOpened: { setForm(null); scroll.contentY = 0; condition.forceActiveFocus() }
    onClosed: setForm(null)

    contentItem: ColumnLayout {
        spacing: 9
        Label {
            Layout.fillWidth: true
            text: I18n.t("Правила фокуса", "Focus rules")
            font.bold: true
            font.pixelSize: Math.round(16 * FontConfig.scale)
            wrapMode: Text.Wrap
        }
        PopupFormViewport {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: ruleForm.implicitHeight
            ColumnLayout {
                id: ruleForm
                width: scroll.width
                spacing: 6
                Label {
                    Layout.fillWidth: true
                    color: Theme.fgMuted
                    wrapMode: Text.Wrap
                    text: I18n.t("Правило действует, пока есть точное совпадение. Когда оно исчезнет, ручной режим не изменится. История остаётся в памяти.", "A rule applies while its exact condition matches. When it ends, manual settings stay unchanged. History is kept in memory.")
                }
                ComboBox { id: condition; objectName: "focusCondition"; Layout.fillWidth: true; model: editor.kindLabels; Accessible.name: I18n.t("Условие", "Condition") }
                TextField {
                    id: valueField
                    objectName: "focusValue"
                    Layout.fillWidth: true
                    placeholderText: editor.examples[condition.currentIndex] || ""
                    Accessible.name: I18n.t("Точное значение условия", "Exact match value")
                    selectByMouse: true
                    onAccepted: editor.submit()
                }
                ComboBox { id: effect; objectName: "focusEffect"; Layout.fillWidth: true; model: editor.actionLabels; Accessible.name: I18n.t("Действие", "Action") }
                RowLayout {
                    Layout.fillWidth: true
                    Button {
                        objectName: "focusSave"
                        text: editor.editing ? I18n.t("Сохранить", "Save rule") : I18n.t("Добавить правило", "Add rule")
                        enabled: valueField.text.trim() !== ""
                        onClicked: editor.submit()
                    }
                    Button { visible: !!editor.editing; text: I18n.t("Отмена", "Cancel"); onClicked: editor.setForm(null) }
                }
                Label { visible: text !== ""; text: editor.status; color: Theme.red; Layout.fillWidth: true; wrapMode: Text.Wrap }
                Label {
                    Layout.fillWidth: true
                    font.bold: true
                    text: I18n.t("Сохранённые правила: ", "Saved rules: ") + NotificationService.focusRules.length
                }
                Repeater {
                    model: NotificationService.focusRules
                    delegate: ColumnLayout {
                        id: entry
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 0
                        Label {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: editor.kindLabels[editor.kinds.indexOf(entry.modelData.kind)] + ": " + entry.modelData.value
                            wrapMode: Text.WrapAnywhere
                        }
                        Label { Layout.fillWidth: true; color: Theme.fgMuted; text: editor.actionLabels[editor.actions.indexOf(entry.modelData.action)]; wrapMode: Text.Wrap }
                        GridLayout {
                            Layout.fillWidth: true
                            columns: ruleForm.width >= 240 * FontConfig.scale ? 3 : 2
                            CheckBox {
                                text: I18n.t("Вкл", "On")
                                checked: entry.modelData.enabled
                                Accessible.name: I18n.t("Включить правило: ", "Enable rule: ") + entry.modelData.value
                                onClicked: {
                                    const r = entry.modelData
                                    if (editor.editing) editor.setForm(null)
                                    NotificationService.editRule(r, r.kind, r.value, r.action, checked)
                                }
                            }
                            Button { text: I18n.t("Изменить", "Edit"); onClicked: editor.setForm(entry.modelData) }
                            Button {
                                text: I18n.t("Удалить", "Remove")
                                onClicked: { const r = entry.modelData; if (editor.editing) editor.setForm(null); NotificationService.removeRule(r) }
                            }
                        }
                    }
                }
            }
        }
        Button { Layout.alignment: Qt.AlignRight; text: I18n.t("Готово", "Done"); onClicked: editor.close() }
    }
}
