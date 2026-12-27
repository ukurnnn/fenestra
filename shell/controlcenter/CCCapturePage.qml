pragma ComponentBehavior: Bound
import QtQuick
import ".."

Flickable {
    id: capturePage
    property var cc: null
    anchors.fill: parent
    clip: true
    readonly property bool previewReady: preview.status === Image.Ready
    readonly property bool hasResult: ScreenshotService.lastPath !== ""
    readonly property bool wideTiles: width >= 480 * FontConfig.scale
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: body.implicitHeight
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: capturePage
        groups: [[screenTile, windowTile, areaTile], [recordTile],
                 [openTile, copyTile, settingsTile]]
    }

    // Only the explicit press owns this timer. Reopening cancels it immediately,
    // even if the user dismisses the controls a second time before it expires.
    Timer {
        id: afterHide
        property string action: ""
        interval: 250
        onTriggered: {
            if (capturePage.cc?.visible) return
            switch (action) {
            case "area": ScreenshotService.captureArea(); break
            case "window": ScreenshotService.captureWindow(); break
            case "screen": ScreenshotService.captureScreen(); break
            case "record": ScreenshotService.startRecording(); break
            }
        }
    }
    Connections {
        target: capturePage.cc
        function onVisibleChanged() {
            if (!capturePage.cc.visible) return
            if (afterHide.running) {
                afterHide.stop()
                ScreenshotService.captureCancelled()
            }
            capturePage.checkVisibleResult()
        }
        function onCurrentPageChanged() { capturePage.checkVisibleResult() }
    }
    function checkVisibleResult() {
        if (cc?.visible && cc.currentPage === "capture") ScreenshotService.checkLast()
    }
    Component.onCompleted: Qt.callLater(checkVisibleResult)
    function start(kind) {
        if (!cc || afterHide.running) return
        cc.visible = false
        afterHide.action = kind
        afterHide.start()
    }
    function modeName(kind) {
        switch (kind) {
        case "screen": return I18n.t("Экран", "Screen")
        case "window": return I18n.t("Окно", "Window")
        case "area": return I18n.t("Область", "Region")
        case "record": return I18n.t("Запись", "Recording")
        default: return I18n.t("Снимок", "Screenshot")
        }
    }
    component Label: Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: capturePage.cc?.labelInk ?? Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
    }
    component Hint: Label {
        color: capturePage.cc?.detailInk ?? Theme.fgMuted
        font.pixelSize: Math.round(11 * FontConfig.scale)
    }
    component Command: CCAction {
        required property int navIndex
        keyboardFocused: capturePage.gridNavigation.focused && capturePage.cc.contentFocusIndex === navIndex
        width: (body.width - 16) / 3
        height: Math.max(42, Math.round(38 * FontConfig.scale))
    }
    // Draw the three scopes in logical pixels; they work without icon fonts.
    component ScopeMark: Item {
        id: mark
        required property string scope
        required property color ink
        width: Math.round(25 * FontConfig.scale)
        height: Math.round(21 * FontConfig.scale)
        readonly property int line: Math.max(1, Math.round(1.4 * FontConfig.scale))
        Accessible.ignored: true
        Rectangle {
            visible: mark.scope !== "area"
            width: parent.width
            height: parent.height - (mark.scope === "screen" ? 5 : 2)
            y: mark.scope === "screen" ? 0 : 1
            color: "transparent"; radius: 3
            border.width: mark.line; border.color: mark.ink
            Rectangle {
                x: mark.scope === "window" ? 2 : Math.round((parent.width - width) / 2)
                y: mark.scope === "window" ? Math.round(parent.height * 0.3) : parent.height + 2
                width: mark.scope === "window" ? parent.width - 4 : Math.round(parent.width * 0.46)
                height: mark.line; color: mark.ink
            }
        }
        Repeater {
            model: mark.scope === "area" ? 4 : 0
            delegate: Item {
                required property int index
                width: mark.width / 3; height: mark.height / 3
                x: index % 2 ? mark.width - width : 0
                y: index >= 2 ? mark.height - height : 0
                Rectangle { width: parent.width; height: mark.line; y: parent.index >= 2 ? parent.height - height : 0; color: mark.ink }
                Rectangle { width: mark.line; height: parent.height; x: parent.index % 2 ? parent.width - width : 0; color: mark.ink }
            }
        }
    }
    component Scope: Command {
        id: tile
        required property string scope
        required property string instruction
        height: Math.round((capturePage.wideTiles ? 76 : 62) * FontConfig.scale)
        text: capturePage.modeName(scope)
        subtext: capturePage.wideTiles ? instruction : ""
        Accessible.description: instruction
        iconDelegate: Component { ScopeMark { scope: tile.scope; ink: tile.ink } }
        enabled: !ScreenshotService.busy
        onClicked: capturePage.start(scope)
    }

    Column {
        id: body
        width: capturePage.width
        spacing: 8
        bottomPadding: 16
        Label {
            text: I18n.t("Что снять?", "What would you like to capture?")
            font.bold: true
        }
        Row {
            spacing: 8
            Scope { id: screenTile; navIndex: 0; scope: "screen"; instruction: I18n.t("Активный монитор", "Focused monitor") }
            Scope { id: windowTile; navIndex: 1; scope: "window"; instruction: I18n.t("Только активное окно", "Focused window only") }
            Scope { id: areaTile; navIndex: 2; scope: "area"; instruction: I18n.t("Выделить мышью", "Drag to select") }
        }
        Hint {
            text: I18n.t("Панель скроется, снимок сохранится в PNG. Esc отменяет выбор области.",
                         "The panel hides and the screenshot saves as PNG. Esc cancels a region selection.")
        }
        Command {
            id: recordTile
            kind: ScreenshotService.recording ? CCAction.Destructive : CCAction.Primary
            navIndex: 3
            width: parent.width
            text: ScreenshotService.finalizing ? I18n.t("Проверка видео…", "Checking video…")
                : ScreenshotService.stopping ? I18n.t("Завершение записи…", "Stopping recording…")
                : ScreenshotService.recording ? I18n.t("Остановить и сохранить запись", "Stop and save recording")
                : I18n.t("Записать экран без звука", "Record screen without audio")
            active: ScreenshotService.recording
            enabled: !ScreenshotService.finalizing && !ScreenshotService.stopping
            onClicked: ScreenshotService.recording ? ScreenshotService.stopRecording() : capturePage.start("record")
        }

        Label {
            topPadding: 4
            text: I18n.t("Последний сохранённый файл", "Last saved capture")
            font.bold: true
        }
        Rectangle {
            id: card
            width: parent.width
            readonly property int inset: 12
            readonly property bool withPreview: ScreenshotService.lastAvailable && ScreenshotService.lastPreview !== ""
            readonly property bool sideBySide: withPreview && width >= 365 * FontConfig.scale
            height: inset * 2 + (sideBySide ? Math.max(thumbnail.height, details.implicitHeight)
                : thumbnail.height + (withPreview ? inset : 0) + details.implicitHeight)
            radius: Theme.tileRadius
            color: Theme.chipFill
            border.color: Theme.chipFillHover
            Item {
                id: thumbnail
                x: card.inset
                y: card.sideBySide ? (card.height - height) / 2 : card.inset
                width: card.sideBySide ? Math.min(216, card.width * .35) : card.width - 2 * card.inset
                height: card.withPreview ? Math.max(54, Math.min(116, width * .58)) : 0
                visible: card.withPreview
                Image {
                    id: preview
                    anchors.fill: parent
                    source: ScreenshotService.lastPreview
                    sourceSize.width: 640
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                }
                Hint {
                    anchors.centerIn: parent
                    visible: !capturePage.previewReady
                    horizontalAlignment: Text.AlignHCenter
                    text: preview.status === Image.Loading ? I18n.t("Загрузка…", "Loading…")
                                                           : I18n.t("Миниатюра недоступна", "Preview unavailable")
                }
            }
            Column {
                id: details
                x: card.sideBySide ? thumbnail.x + thumbnail.width + card.inset : card.inset
                y: card.sideBySide ? (card.height - implicitHeight) / 2
                   : card.inset + thumbnail.height + (card.withPreview ? card.inset : 0)
                width: card.width - x - card.inset
                spacing: 5
                Label {
                    visible: capturePage.hasResult
                    font.bold: true
                    text: {
                        const format = ScreenshotService.lastKind === "video" ? "MP4" : "PNG"
                        const size = ScreenshotService.lastPixelWidth && ScreenshotService.lastPixelHeight
                            ? "  ·  " + ScreenshotService.lastPixelWidth + " × " + ScreenshotService.lastPixelHeight : ""
                        return capturePage.modeName(ScreenshotService.lastMode) + "  ·  " + format + size
                    }
                }
                Hint {
                    objectName: "capture-result-path"
                    // Ordinary empty-state copy wraps on word boundaries, while
                    // a real path may be one very long, unbroken filename.
                    wrapMode: capturePage.hasResult ? Text.WrapAnywhere : Text.WrapAtWordBoundaryOrAnywhere
                    text: {
                        if (!capturePage.hasResult)
                            return I18n.t("Снимите экран, окно или область. Здесь появятся файл и предпросмотр.",
                                          "Capture a screen, window or region to see the file and preview here.")
                        const path = ScreenshotService.lastPath
                        const home = ScreenshotService.expandDirectory("~") + "/"
                        return path.startsWith(home) ? "~/" + path.slice(home.length) : path
                    }
                }
            }
        }
        Row {
            spacing: 8
            Command {
                id: openTile
                navIndex: 4
                text: I18n.t("Открыть", "Open")
                enabled: ScreenshotService.lastAvailable
                onClicked: ScreenshotService.openLast()
            }
            Command {
                id: copyTile
                navIndex: 5
                text: ScreenshotService.lastKind === "video" ? I18n.t("Копировать файл", "Copy file")
                                                            : I18n.t("Копировать", "Copy image")
                enabled: ScreenshotService.lastAvailable && !ScreenshotService.copying
                onClicked: ScreenshotService.copyLast()
            }
            Command {
                id: settingsTile
                kind: CCAction.Link
                navIndex: 6
                text: I18n.t("Папки…", "Folders…")
                onClicked: capturePage.cc.openPage("general")
            }
        }
        Hint {
            visible: text !== ""
            text: ScreenshotService.message
            wrapMode: Text.WrapAnywhere
        }
    }
}
