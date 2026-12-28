pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import ".."

Flickable {
    id: page
    required property var cc
    property bool busy: false
    property string error: ""
    property string note: ""
    property var entries: []
    property var proposal: null
    readonly property bool selected: !!cc && cc.visible && cc.currentPage === "appthemes"
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: page
        groups: [[rescan], cards, page.proposal ? [applyTile, cancelTile, onceTile] : []]
    }
    anchors.fill: parent
    contentWidth: width
    contentHeight: body.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    onSelectedChanged: if (selected) refresh()
    Component.onCompleted: if (selected) refresh()

    function refresh() { request("list", "") }
    function focusTarget(target) {
        if (!selected) return
        const index = entries.findIndex(entry => entry.id === target)
        if (index >= 0) {
            cc.navZone = "content"
            cc.contentFocusIndex = index + 1
        }
    }
    function cancelProposal() {
        const target = proposal?.target
        proposal = null
        if (target) Qt.callLater(() => focusTarget(target))
    }
    function request(action, target) {
        if (busy) return false
        const once = action === "once"
        if (once) action = "apply"
        const cmd = ["python3", "-I", "-B", "-S", Theme.repoDir + "/tools/app-theme-sync.py", action]
        if (target) cmd.push(target)
        if (action === "apply") cmd.push("--expect", proposal.paletteDigest)
        if (action === "apply" && !once) cmd.push("--auto")
        if (action === "preview") cmd.push("--auto")
        busy = true
        error = ""
        worker.action = action
        worker.command = cmd
        worker.running = true
        return true
    }
    function instruction(id) {
        switch (id) {
        case "alacritty": return I18n.t("Добавьте путь к fenestra.toml в массив general.import в alacritty.toml.", "Add the path to fenestra.toml to general.import in alacritty.toml.")
        case "kitty": return I18n.t("Подключение цветов в kitty.conf. Перечитайте конфиг Kitty или откройте новое окно.", "Adds a color include to kitty.conf. Reload Kitty or open a new window.")
        case "gtk3": case "gtk4": return I18n.t("Подключает именованные цвета в gtk.css; отдельные темы могут их переопределять. Перезапустите приложение.", "Adds named colors to gtk.css; individual themes may override them. Restart the application.")
        case "neovim": return I18n.t("Выберите :colorscheme fenestra. Для постоянного использования добавьте эту команду в собственную конфигурацию.", "Select :colorscheme fenestra. Add it to your own config for persistent use.")
        case "chromium": return I18n.t("Откройте chrome://extensions, включите режим разработчика, загрузите папку с manifest.json. После изменения цветов перезагрузите тему.", "Open chrome://extensions, enable Developer mode, then Load unpacked from the manifest directory. Reload the theme after colors change.")
        case "firefox": return I18n.t("Откройте about:debugging#/runtime/this-firefox → Загрузить временное дополнение → manifest.json. Тема временная; требуется повторная загрузка после перезапуска.", "Open about:debugging#/runtime/this-firefox → Load Temporary Add-on → manifest.json. Theme is temporary; reload after restart.")
        default: return ""
        }
    }
    Process {
        id: worker
        property string action: ""
        stdout: StdioCollector { id: output }
        onExited: (code, status) => {
            page.busy = false
            try {
                const result = JSON.parse(output.text)
                if (code !== 0 || status !== 0 || result.error)
                    throw new Error(result.error || I18n.t("Ошибка операции", "Operation failed"))
                if (Array.isArray(result.targets)) page.entries = result.targets.filter(x => x.detected || x.configured || x.managed || x.conflict)
                if (action === "preview") {
                    page.proposal = result
                    page.note = ""
                    Qt.callLater(() => {
                        if (!page.selected || !page.proposal) return
                        page.cc.navZone = "content"
                        page.cc.contentFocusIndex = cards.count + 1
                        page.contentY = Math.max(0, page.contentHeight - page.height)
                    })
                } else if (action === "apply" || action === "rollback") {
                    page.proposal = null
                    page.note = action === "apply" ? I18n.t("Цвета записаны", "Colors written")
                        : I18n.t("Управляемые файлы и подключения удалены.", "Managed files and includes removed.")
                    Theme.refreshAppThemeSync()
                    if (result.updated?.length) Qt.callLater(() => page.focusTarget(result.updated[0]))
                }
            } catch (e) { page.error = e.message || String(e) }
        }
    }
    component Label: Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: page.cc?.labelInk ?? Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
    }
    Column {
        id: body
        width: page.width
        spacing: 10
        bottomPadding: 16
        RowLayout {
            width: parent.width
            spacing: 10
            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                wrapMode: Text.Wrap
                color: page.cc?.labelInk ?? Theme.fg
                font.family: FontConfig.family
                text: I18n.t("Цвета из оболочки", "Shell colors")
                font.bold: true
                font.pixelSize: Math.round(14 * FontConfig.scale)
            }
            CCAction {
                id: rescan
                kind: CCAction.Link
                Layout.preferredWidth: Math.min(Math.round(160 * FontConfig.scale), parent.width * 0.53)
                Layout.preferredHeight: Math.round(38 * FontConfig.scale)
                text: page.busy ? I18n.t("Проверка…", "Working…") : I18n.t("Обновить список", "Refresh apps")
                enabled: !page.busy
                keyboardFocused: page.gridNavigation.focused && page.cc.contentFocusIndex === 0
                onClicked: page.refresh()
            }
        }
        Label {
            text: page.entries.length || page.busy ? I18n.t("Перед подключением покажем изменяемые файлы.", "Review changed files before connecting.")
                : I18n.t("Поддерживаемых приложений не найдено.", "No supported applications found.")
            color: page.cc?.detailInk ?? Theme.fgMuted
        }
        Label { visible: !!page.error; color: Theme.red; text: page.error }
        Label { visible: !!page.note; text: page.note }
        Repeater {
            id: cards
            model: page.entries
            delegate: CCReportRow {
                id: card
                required property var modelData
                required property int index
                rowIndex: index
                highlighted: page.gridNavigation.isFocused(cards, index)
                width: body.width
                implicitHeight: details.implicitHeight + 20
                height: implicitHeight
                function activate() { if (actionTile.enabled) actionTile.activate() }
                Column {
                    id: details
                    anchors.centerIn: parent
                    width: parent.width - 22
                    spacing: 6
                    RowLayout {
                        width: parent.width
                        spacing: 8
                        Column {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 3
                            Label {
                                text: card.modelData.name
                                font.bold: true
                            }
                            Label {
                                text: card.modelData.managed
                                    ? (card.modelData.auto ? I18n.t("Автосинхронизация", "Auto-sync") : I18n.t("Одноразовый экспорт", "One-time export"))
                                    : card.modelData.detected ? I18n.t("Найдено", "Detected") : I18n.t("Найдена конфигурация", "Configuration found")
                                color: page.cc?.detailInk ?? Theme.fgMuted
                            }
                        }
                        CCAction {
                            id: actionTile
                            kind: CCAction.Secondary
                            Layout.preferredWidth: Math.min(Math.round(148 * FontConfig.scale), parent.width * 0.51)
                            Layout.preferredHeight: Math.max(42, Math.round(40 * FontConfig.scale))
                            enabled: !page.busy && !card.modelData.conflict && (card.modelData.detected || card.modelData.configured || card.modelData.managed)
                            active: card.modelData.managed
                            keyboardFocused: page.gridNavigation.isFocused(cards, card.index)
                            text: active ? I18n.t("Отключить", "Disable") : I18n.t("Настроить…", "Set up…")
                            Accessible.name: active ? I18n.t("Отключить и откатить", "Disable and roll back") : text
                            onClicked: {
                                page.proposal = null
                                page.request(active ? "rollback" : "preview", card.modelData.id)
                            }
                        }
                    }
                    Label {
                        text: page.instruction(card.modelData.id)
                        visible: card.modelData.managed
                    }
                    Label {
                        visible: !card.modelData.managed && card.modelData.manual
                        text: I18n.t("Нужно ручное подключение", "Manual activation required")
                        color: page.cc?.detailInk ?? Theme.fgMuted
                    }
                    Label { visible: !!card.modelData.conflict; color: Theme.red; text: card.modelData.conflict || "" }
                    Label {
                        visible: card.modelData.managed
                        text: card.modelData.paths.join("\n")
                        color: page.cc?.detailInk ?? Theme.fgMuted
                    }
                    Label {
                        visible: card.modelData.managed
                        text: I18n.t("Отключение откатывает управляемые файлы.", "Disabling rolls back managed files.")
                        color: page.cc?.detailInk ?? Theme.fgMuted
                    }
                }
            }
        }
        Rectangle {
            id: previewPanel
            visible: !!page.proposal
            width: parent.width
            height: visible ? previewDetails.implicitHeight + 20 : 0
            radius: Theme.tileRadius
            color: Theme.chipFill
            Column {
                id: previewDetails
                anchors.centerIn: parent
                width: parent.width - 22
                spacing: 8
                Label {
                    text: I18n.t("Подключение: ", "Set up: ") + (page.entries.find(e => e.id === page.proposal?.target)?.name || "")
                    font.bold: true
                }
                Label {
                    text: page.instruction(page.proposal?.target)
                }
                Label { text: I18n.t("Будут изменены только эти файлы", "Only these files will change"); font.bold: true }
                Flow {
                    width: parent.width
                    spacing: 5
                    Repeater {
                        model: page.proposal ? [page.proposal.palette.bg, page.proposal.palette.fg, page.proposal.palette.accent, page.proposal.palette.accent2] : []
                        delegate: Rectangle {
                            required property string modelData
                            width: Math.round(38 * FontConfig.scale); height: Math.round(26 * FontConfig.scale)
                            radius: 5; color: modelData; border.color: Theme.glassEdge; border.width: 1
                        }
                    }
                }
                Label { text: page.proposal ? page.proposal.operations.map(x => x.path).join("\n") : "" }
                Label { text: I18n.t("Синхронизация обновляет цвета при смене палитры. Откат сохраняет сторонние правки и резервные копии.", "Sync follows palette changes. Rollback preserves unrelated edits and backups.") }
                Row {
                    width: parent.width
                    spacing: 6
                    readonly property real cancelWidth: Math.min(Math.round(116 * FontConfig.scale), Math.max(0, (width - spacing) * 0.34))
                    CCAction {
                        id: applyTile
                        kind: CCAction.Primary
                        width: Math.min(Math.round(225 * FontConfig.scale), Math.max(0, parent.width - parent.cancelWidth - parent.spacing))
                        height: Math.round(44 * FontConfig.scale)
                        text: I18n.t("Включить синхронизацию", "Enable sync")
                        active: true
                        enabled: !!page.proposal && !page.busy
                        keyboardFocused: page.gridNavigation.focused && page.cc.contentFocusIndex === cards.count + 1
                        onClicked: page.request("apply", page.proposal.target)
                    }
                    CCAction {
                        id: cancelTile
                        kind: CCAction.Link
                        width: parent.cancelWidth
                        height: Math.round(44 * FontConfig.scale)
                        text: I18n.t("Отмена", "Cancel")
                        enabled: !!page.proposal && !page.busy
                        keyboardFocused: page.gridNavigation.focused && page.cc.contentFocusIndex === cards.count + 2
                        onClicked: page.cancelProposal()
                    }
                }
                CCAction {
                    id: onceTile
                    kind: CCAction.Secondary
                    width: parent.width
                    height: Math.round(40 * FontConfig.scale)
                    text: I18n.t("Применить один раз", "Apply once")
                    enabled: !!page.proposal && !page.busy
                    keyboardFocused: page.gridNavigation.focused && page.cc.contentFocusIndex === cards.count + 3
                    onClicked: page.request("once", page.proposal.target)
                }
            }
        }
    }
}
