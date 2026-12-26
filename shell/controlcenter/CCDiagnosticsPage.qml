pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Flickable {
    id: diagnosticsPage
    property var cc: null
    property bool ready: false
    readonly property bool selected: ready && !!cc && cc.visible && cc.currentPage === "diagnostics"
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: diagnosticsPage
        groups: [[refreshButton], cards]
    }
    property var snapshot: null
    property bool failed: false
    property double checkedAt: 0
    readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("../tools/maintenance.py")).replace(/^file:\/\//, ""))
    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: body.implicitHeight
    Component.onCompleted: ready = true
    onSelectedChanged: if (selected) refresh()

    function refresh() {
        if (!selected || probe.running) return
        failed = false
        probe.running = true
    }

    Process {
        id: probe
        command: ["/usr/bin/env", "python3", "-B", diagnosticsPage.helper, "doctor", "--json"]
        stdout: StdioCollector { id: output }
        onExited: (code, status) => {
            try {
                // Exit 1 also carries a complete report when a check needs attention.
                if (status !== 0 || (code !== 0 && code !== 1)) throw new Error()
                const next = JSON.parse(output.text)
                if (next.version !== 1 || !next.settings || !next.tools) throw new Error()
                diagnosticsPage.snapshot = next
                diagnosticsPage.checkedAt = Date.now()
            } catch (_) {
                diagnosticsPage.snapshot = null
                diagnosticsPage.checkedAt = 0
                diagnosticsPage.failed = true
            }
        }
    }

    function screenText() {
        const lines = []
        const screens = Quickshell.screens
        for (let i = 0; i < screens.length; i++) {
            const out = screens[i]
            // Logical coordinates and Qt's effective DPR (not physical panel DPI).
            lines.push(I18n.t("Экран ", "Display ") + (i + 1) + ": " + out.width + " × " + out.height
                       + " · " + Math.round(out.devicePixelRatio * 100) + "%")
        }
        return lines.join("\n") || I18n.t("Нет выходов", "No outputs")
    }

    readonly property var details: {
        if (!selected) return []
        const rows = []
        const add = (title, detail) => rows.push({ title, detail })
        if (snapshot) {
            const present = snapshot.install === "linked" ? I18n.t("Символическая ссылка", "Symbolic link")
                    : snapshot.install === "directory" ? I18n.t("Каталог", "Directory")
                    : I18n.t("Не найдена (это возможно при запуске через qs -p)", "Not found (expected for a standalone qs -p run)")
            add(I18n.t("Установка в XDG_CONFIG_HOME/quickshell", "Installation in XDG_CONFIG_HOME/quickshell"), present)
            const lockPam = snapshot.lockPam
            add(I18n.t("Блокировка экрана · PAM", "Session lock · PAM"),
                lockPam === "plausible" ? I18n.t("Синтаксис выглядит корректным; пароль не проверялся.", "Syntax looks plausible; password not tested.")
                : lockPam === "invalid" ? I18n.t("Некорректная конфигурация quickshell. Исправьте до блокировки.", "Malformed quickshell configuration. Repair it before locking.")
                : lockPam === "missing" ? I18n.t("Нет службы PAM quickshell. Настройте её до блокировки.", "Missing quickshell PAM service. Configure it before locking.")
                : I18n.t("Не удалось проверить PAM. См. документацию.", "Could not check PAM. See the documentation."))
            const states = snapshot.settings
            const byState = state => Object.keys(states).filter(k => states[k] === state)
            const lines = [I18n.t("Корректный JSON: %1. Не заданы: %2.", "Valid JSON: %1. Unset: %2.")
                                .arg(byState("ok").length).arg(byState("unset").length)]
            for (const [status, prefix] of [["invalid", I18n.t("Некорректны: ", "Invalid: ")],
                                           ["unchecked", I18n.t("Не проверены: ", "Not checked: ")]]) {
                const names = byState(status)
                if (names.length) lines.push(prefix + names.join(", "))
            }
            add(I18n.t("Файлы настроек", "Settings files"), lines.join("\n"))
            const tools = Object.keys(snapshot.tools)
            const absent = tools.filter(tool => !snapshot.tools[tool])
            add(I18n.t("Утилиты в PATH", "Commands in PATH"),
                I18n.t("Найдено: ", "Found: ") + (tools.length - absent.length) + " / " + tools.length
                + (absent.length ? "\n" + I18n.t("Не найдены: ", "Not found: ") + absent.join(", ") : ""))
        }
        add(CompositorService.compositorId === "unknown" ? I18n.t("События композитора", "Compositor events")
            : I18n.t("События %1", "%1 events").arg(CompositorService.compositorName), CompositorService.streamConnected
            ? I18n.t("Снимок рабочих пространств получен", "Workspace snapshot received")
            : (CompositorService.socketPath ? I18n.t("Ожидание подключения", "Waiting for connection")
                                      : I18n.t("Сокет не задан в этой сессии", "No socket set for this session")))
        add(I18n.t("Экраны · логический размер и масштаб Qt", "Displays · logical size and Qt scale"), screenText())
        add(I18n.t("Если оболочка не открывается", "If the shell won’t open"),
            I18n.t("Из каталога репозитория запустите в отдельной сессии Wayland и D-Bus:",
                   "From the repository, in a separate Wayland and D-Bus session, run:")
            + "\npython3 -B shell/tools/maintenance.py safe\n"
            + I18n.t("Откроется временный Classic с программной отрисовкой.", "This opens a temporary Classic shell with software rendering."))
        return rows
    }

    component Label: Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: diagnosticsPage.cc?.labelInk ?? Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
    }
    Column {
        id: body
        width: diagnosticsPage.width
        spacing: 8
        bottomPadding: 16
        Label {
            text: I18n.t("Локальная проверка. Ничего не меняет и не отправляет. В отчёте нет содержимого настроек или журналов.",
                         "Local checks only. Nothing is changed or sent. The report contains no settings values or logs.")
            color: diagnosticsPage.cc?.detailInk ?? Theme.fgMuted
        }
        CCAction {
            id: refreshButton
            kind: CCAction.Link
            width: Math.min(parent.width, Math.round(260 * FontConfig.scale))
            height: Math.max(42, Math.round(42 * FontConfig.scale))
            inlineContent: true
            text: probe.running ? I18n.t("Проверка…", "Checking…") : I18n.t("Проверить ещё раз", "Check again")
            enabled: !probe.running
            keyboardFocused: diagnosticsPage.gridNavigation.focused && diagnosticsPage.cc.contentFocusIndex === 0
            onClicked: diagnosticsPage.refresh()
        }
        Label {
            visible: diagnosticsPage.failed || diagnosticsPage.checkedAt > 0
            text: diagnosticsPage.failed ? I18n.t("Не удалось прочитать отчёт. Проверьте доступность python3.", "Couldn’t read the report. Check that python3 is available.")
                              : I18n.t("Файлы и утилиты проверены в ", "Files and commands checked at ") + Qt.formatDateTime(new Date(diagnosticsPage.checkedAt), "HH:mm:ss")
        }
        Repeater {
            id: cards
            model: diagnosticsPage.details
            delegate: Rectangle {
                id: card
                required property var modelData
                required property int index
                width: body.width
                height: content.implicitHeight + 20
                color: Theme.chipFill
                radius: Theme.tileRadius
                border.color: diagnosticsPage.gridNavigation.isFocused(cards, index) ? Theme.accent : Theme.chipFillHover
                Column {
                    id: content
                    anchors.centerIn: parent
                    width: parent.width - 22
                    spacing: 4
                    Label { text: card.modelData.title; font.bold: true }
                    Label { text: card.modelData.detail; color: diagnosticsPage.cc?.detailInk ?? Theme.fgMuted }
                }
            }
        }
    }
}
