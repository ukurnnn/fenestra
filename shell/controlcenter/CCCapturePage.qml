pragma ComponentBehavior: Bound
import QtQuick
import ".."

Flickable {
    id: capturePage
    property var cc: null
    anchors.fill: parent
    clip: true
    readonly property bool previewReady: preview.status === Image.Ready
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: body.implicitHeight
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: capturePage
        groups: [[screenTile, windowTile, areaTile], [recordTile],
                 [openTile, copyTile, settingsTile]]
    }

    // Hide the layer before capturing, so the controls are never the subject.
    // The delay belongs to this user action; no automatic capture on page open.
    Timer {
        id: afterHide
        property string action: ""
        interval: 250
        onTriggered: {
            if (capturePage.cc?.visible) return  // reopened during the delay
            switch (action) {
            case "area": ScreenshotService.captureArea(); break
            case "window": ScreenshotService.captureWindow(); break
            case "screen": ScreenshotService.captureScreen(); break
            case "record": ScreenshotService.startRecording(); break
            }
        }
    }
    function start(kind) {
        if (!cc || afterHide.running) return
        cc.visible = false
        afterHide.action = kind
        afterHide.start()
    }
    component Label: Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: capturePage.cc?.labelInk ?? Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
    }
    component Command: CCTile {
        required property int navIndex
        keyboardFocused: capturePage.gridNavigation.focused && capturePage.cc.contentFocusIndex === navIndex
        width: (body.width - 16) / 3
        height: Math.max(50, Math.round(44 * FontConfig.scale))
    }

    Column {
        id: body
        width: capturePage.width
        spacing: 10
        bottomPadding: 16
        Label {
            text: I18n.t("Снимок экрана", "Screenshot")
            font.bold: true
        }
        Row {
            spacing: 8
            Command {
                id: screenTile
                navIndex: 0
                text: I18n.t("Экран", "Screen")
                enabled: !ScreenshotService.busy
                onClicked: capturePage.start("screen")
            }
            Command {
                id: windowTile
                navIndex: 1
                text: I18n.t("Окно", "Window")
                enabled: !ScreenshotService.busy
                onClicked: capturePage.start("window")
            }
            Command {
                id: areaTile
                navIndex: 2
                text: I18n.t("Область", "Region")
                enabled: !ScreenshotService.busy
                onClicked: capturePage.start("area")
            }
        }
        Command {
            id: recordTile
            navIndex: 3
            width: parent.width
            text: ScreenshotService.finalizing ? I18n.t("Проверка видео…", "Checking video…")
                : ScreenshotService.stopping ? I18n.t("Завершение записи…", "Stopping recording…")
                : ScreenshotService.recording ? I18n.t("Остановить и сохранить", "Stop and save")
                : I18n.t("Начать запись экрана", "Start screen recording")
            active: ScreenshotService.recording
            enabled: !ScreenshotService.finalizing && !ScreenshotService.stopping
            onClicked: ScreenshotService.recording ? ScreenshotService.stopRecording() : capturePage.start("record")
        }
        Label {
            text: I18n.t("Панель закроется перед захватом. Запись без звука; остановить её можно здесь или на панели.",
                         "Controls close before capture. Recording is silent; stop it here or from the bar.")
            color: capturePage.cc?.detailInk ?? Theme.fgMuted
        }
        Label {
            text: I18n.t("Последний результат", "Latest capture")
            font.bold: true
        }
        Rectangle {
            width: parent.width
            height: Math.max(64, Math.min(196, width * 0.4))
            radius: Theme.tileRadius
            color: Theme.chipFill
            border.color: Theme.chipFillHover
            Image {
                id: preview
                anchors.fill: parent
                anchors.margins: 6
                source: ScreenshotService.lastPreview
                sourceSize.width: 720
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
            }
            Label {
                anchors.centerIn: parent
                width: parent.width - 18
                horizontalAlignment: Text.AlignHCenter
                visible: !capturePage.previewReady
                text: !ScreenshotService.lastPath ? I18n.t("В этой сессии ещё нет снимков или записей.", "No captures in this session yet.")
                    : preview.status === Image.Loading ? I18n.t("Загрузка…", "Loading…")
                    : I18n.t("Нет миниатюры. Файл можно открыть.", "No thumbnail. Open the saved file to view it.")
            }
        }
        Label {
            visible: !!ScreenshotService.lastPath
            text: ScreenshotService.lastPath
            wrapMode: Text.WrapAnywhere
        }
        Row {
            spacing: 8
            Command {
                id: openTile
                navIndex: 4
                text: I18n.t("Открыть", "Open")
                enabled: !!ScreenshotService.lastPath
                onClicked: ScreenshotService.openLast()
            }
            Command {
                id: copyTile
                navIndex: 5
                text: ScreenshotService.lastKind === "video" ? I18n.t("Копировать файл", "Copy file")
                                                            : I18n.t("Копировать", "Copy image")
                enabled: !!ScreenshotService.lastPath && !ScreenshotService.copying
                onClicked: ScreenshotService.copyLast()
            }
            Command {
                id: settingsTile
                navIndex: 6
                text: I18n.t("Папки…", "Folders…")
                onClicked: capturePage.cc.openPage("general")
            }
        }
        Label {
            visible: text !== ""
            text: ScreenshotService.message
            color: capturePage.cc?.detailInk ?? Theme.fgMuted
            wrapMode: Text.WrapAnywhere
        }
    }
}
