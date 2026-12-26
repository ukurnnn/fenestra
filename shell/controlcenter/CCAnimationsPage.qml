pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

Item {
    id: page
    anchors.fill: parent
    clip: true
    property var cc: null
    readonly property real contentHeight: previewCard.height + 10 + form.implicitHeight
    readonly property bool presented: !!cc && cc.visible && cc.currentPage === "animations"
    readonly property var replayGroup: [replayButton]
    readonly property var masterGroup: [master]
    readonly property var resetGroup: [resetButton]
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: page
        viewport: scroll
        groups: [page.replayGroup, page.masterGroup, profiles, speeds, page.resetGroup]
    }
    readonly property real previewDuration: Theme.motionEnabled
        ? (Theme.materialMotion ? Theme.materialSpatial : Theme.motionEnter) : 0
    readonly property bool previewRunning: demo.running
    readonly property real previewPosition: demo.spatial
    readonly property real previewOpacity: demo.fade

    // A user-triggered, finite preview; no render loop survives a hidden page.
    function replay() {
        if (!presented) return
        demo.stop()
        if (!Theme.motionEnabled) {
            demo.spatial = 1
            demo.fade = 1
            return
        }
        demo.spatial = 0
        demo.fade = 0
        demo.start()
    }
    function schedulePreview() { Qt.callLater(page.replay) }
    onPresentedChanged: {
        if (presented) schedulePreview()
        else {
            demo.stop()
            demo.spatial = 1
            demo.fade = 1
        }
    }
    Connections {
        target: Theme
        function onMotionEnabledChanged() { page.schedulePreview() }
        function onMotionProfileChanged() { page.schedulePreview() }
        function onMotionSpeedChanged() { page.schedulePreview() }
        function onRenderStyleChanged() { page.schedulePreview() }
    }

    component SectionTitle: Text {
        width: parent.width
        color: Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(14 * FontConfig.scale)
        font.bold: true
        wrapMode: Text.Wrap
    }

    component HelpText: Text {
        width: parent.width
        color: Theme.fgMuted
        font.family: FontConfig.family
        font.pixelSize: Math.round(10 * FontConfig.scale)
        wrapMode: Text.Wrap
    }

    // One fixed preview remains visible while the user changes motion settings
    // below it. The separate scroll viewport is also used for keyboard reveal.
    Rectangle {
        id: previewCard
        objectName: "motion-preview"
        width: parent.width
        height: previewContent.implicitHeight + 20
        radius: Theme.tileRadius
        color: Theme.tileFill(false, false)
        border.width: 1
        border.color: Theme.glassEnabled ? Theme.glassBorder : Theme.chipFillHover

        ColumnLayout {
            id: previewContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 9

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("Предпросмотр", "Motion preview")
                        color: Theme.tileInk(false, false, false, previewCard.color)
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(13 * FontConfig.scale)
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: (Theme.motionEnabled ? Math.round(page.previewDuration) + I18n.t(" мс · ", " ms · ") : I18n.t("Мгновенно · ", "Instant · "))
                            + (Theme.materialActive ? "Material UI" : Theme.glassEnabled ? I18n.t("Стекло", "Glass") : I18n.t("Классика", "Classic"))
                        color: Theme.tileInk(false, false, true, previewCard.color)
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(10 * FontConfig.scale)
                        elide: Text.ElideRight
                    }
                }

                CCTile {
                    id: replayButton
                    objectName: "motion-replay"
                    Layout.preferredWidth: Math.max(104, Math.round(100 * FontConfig.scale))
                    Layout.preferredHeight: Math.max(36, Math.round(32 * FontConfig.scale))
                    text: I18n.t("Повторить", "Replay")
                    keyboardFocused: page.gridNavigation.isFocused(page.replayGroup, 0)
                    onClicked: page.replay()
                }
            }

            Rectangle {
                id: scene
                objectName: "motion-preview-scene"
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(62, Math.round(52 * FontConfig.scale))
                radius: 8
                clip: true
                color: Theme.surface
                border.width: 1
                border.color: Theme.surface1

                Rectangle {
                    id: demoBar
                    x: 8
                    y: 8
                    width: Math.max(70, Math.floor(scene.width * 0.39))
                    height: Math.max(24, Math.round(24 * FontConfig.scale))
                    radius: height / 2
                    color: Theme.tileFill(false, false)
                    border.width: Theme.glassEnabled ? 1 : 0
                    border.color: Theme.glassBorder
                    readonly property real cell: (width - 6) / 3

                    Rectangle {
                        x: 3 + 2 * demoBar.cell * demo.spatial
                        y: 3
                        width: demoBar.cell
                        height: parent.height - 6
                        radius: height / 2
                        color: Theme.tileSelectedFill
                    }
                    Row {
                        anchors.fill: parent
                        anchors.margins: 3
                        Repeater {
                            model: ["1", "2", "3"]
                            delegate: Text {
                                required property int index
                                required property string modelData
                                width: demoBar.cell
                                height: demoBar.height - 6
                                text: modelData
                                color: index === Math.max(0, Math.min(2, Math.round(2 * demo.spatial)))
                                    ? Theme.tileSelectedInk : Theme.tileInk(false, false, false, demoBar.color)
                                font.family: FontConfig.family
                                font.pixelSize: Math.round(10 * FontConfig.scale)
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }

                Rectangle {
                    id: sample
                    width: Math.max(80, Math.floor(scene.width * 0.49))
                    height: scene.height - 16
                    x: scene.width - width - 8
                    y: 8 + (1 - demo.spatial) * 9 * Theme.motionIntensity
                    scale: 1 - (1 - demo.spatial) * 0.10 * Theme.motionIntensity
                    opacity: Math.max(0, Math.min(1, demo.fade))
                    radius: Math.min(Theme.popupRadius, 13)
                    color: Theme.glassPanelStrong
                    border.color: Theme.glassBorderStrong
                    border.width: 1
                    transformOrigin: Item.Top
                    Column {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 4
                        Text {
                            width: parent.width
                            text: I18n.t("Панель", "Panel")
                            color: Theme.fg
                            font.family: FontConfig.family
                            font.pixelSize: Math.round(10 * FontConfig.scale)
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Rectangle { width: Math.round(parent.width * 0.84); height: 4; radius: 2; color: Theme.accent }
                        Rectangle { width: Math.round(parent.width * 0.52); height: 4; radius: 2; color: Theme.overlay }
                    }
                }
            }
        }
    }

    ParallelAnimation {
        id: demo
        property real spatial: 1
        property real fade: 1
        NumberAnimation {
            target: demo
            property: "spatial"
            from: 0
            to: 1
            duration: Math.max(1, page.previewDuration)
            easing.type: Theme.materialMotion && Theme.motionOvershoot > 0 ? Easing.OutBack : Easing.OutCubic
            easing.overshoot: Theme.motionOvershoot
        }
        NumberAnimation {
            target: demo
            property: "fade"
            from: 0
            to: 1
            duration: Math.max(1, Theme.materialMotion ? Theme.materialFade : Theme.motionFeedback)
            easing.type: Easing.OutCubic
        }
    }

    Flickable {
        id: scroll
        objectName: "motion-form-scroll"
        anchors.top: previewCard.bottom
        anchors.topMargin: 10
        anchors.bottom: parent.bottom
        width: parent.width
        contentWidth: width
        contentHeight: form.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: form
            width: parent.width
            spacing: 10
            bottomPadding: 8

            CCSwitch {
                id: master
                objectName: "motion-master"
                width: parent.width
                text: I18n.t("Анимации интерфейса", "Interface animations")
                checked: Theme.sheenEnabled
                keyboardFocused: page.gridNavigation.isFocused(page.masterGroup, 0)
                onToggled: Theme.setSheenEnabled(checked)
            }

            HelpText {
                text: !Theme.sheenEnabled
                    ? I18n.t("Переходы отключены. Выбранные параметры сохраняются.", "Transitions are off. Your preferences are retained.")
                    : AutomationService.reduceMotion
                    ? I18n.t("Сценарий сейчас ограничивает движение.", "An automation scenario is currently reducing motion.")
                    : Theme.motionProfile === "reduced"
                    ? I18n.t("Минимум движения: переходы мгновенные.", "Reduced motion: transitions are instant.")
                    : I18n.t("Изменения применяются сразу во всей оболочке.", "Changes apply immediately across the shell.")
            }

            SectionTitle { text: I18n.t("Характер движения", "Motion profile") }

            Item {
                width: parent.width
                height: profiles.implicitHeight
                CCTileGrid {
                    id: profiles
                    width: parent.width
                    anchors.top: parent.top
                    minTileWidth: Math.round(150 * FontConfig.scale)
                    maxTileWidth: Math.round(220 * FontConfig.scale)
                    maxColumns: width >= 4 * minTileWidth + 3 * spacing ? 4 : 2
                    spacing: 8
                    tileHeight: Math.max(52, Math.round(52 * FontConfig.scale))
                    model: [
                        { id:"calm", icon:"󰾆", name:I18n.t("Спокойные", "Calm"), detail:I18n.t("Меньше упругости", "Less bounce") },
                        { id:"standard", icon:"󰾅", name:I18n.t("Стандартные", "Standard"), detail:I18n.t("Сбалансировано", "Balanced motion") },
                        { id:"expressive", icon:"󰓅", name:I18n.t("Выразительные", "Expressive"), detail:I18n.t("Больше упругости", "More bounce") },
                        { id:"reduced", icon:"󰏤", name:I18n.t("Без движения", "Reduced motion"), detail:I18n.t("Мгновенные переходы", "Instant transitions") }
                    ]
                    tileDelegate: CCAction {
                        kind: CCAction.Preview
                        required property var modelData
                        required property int index
                        objectName: "motion-profile-" + modelData.id
                        Layout.preferredWidth: profiles.tileWidth
                        Layout.minimumWidth: 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: profiles.tileHeight
                        Layout.fillHeight: true
                        inlineContent: true
                        icon: modelData.icon
                        iconPixelSize: 16
                        text: modelData.name
                        subtext: modelData.detail
                        subtextMaximumLineCount: 2
                        active: Theme.motionProfile === modelData.id
                        Accessible.checkable: true
                        Accessible.checked: active
                        keyboardFocused: page.gridNavigation.isFocused(profiles, index)
                        onClicked: Theme.setMotionProfile(modelData.id)
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(14 * FontConfig.scale)
                    font.bold: true
                    text: I18n.t("Скорость", "Playback speed")
                    wrapMode: Text.Wrap
                }
                Text {
                    text: Number(Theme.motionSpeed).toFixed(2).replace(/0+$/, "").replace(/\.$/, "") + "×"
                    color: Theme.accent
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(12 * FontConfig.scale)
                    font.bold: true
                }
            }

            Item {
                width: parent.width
                height: speeds.implicitHeight
                CCChoiceGrid {
                    id: speeds
                    width: parent.width
                    anchors.top: parent.top
                    minTileWidth: Math.round(58 * FontConfig.scale)
                    maxTileWidth: Math.round(88 * FontConfig.scale)
                    maxColumns: 5
                    spacing: 6
                    tileHeight: Math.max(38, Math.round(30 * FontConfig.scale))
                    model: [0.5, 0.75, 1, 1.5, 2]
                    tileDelegate: CCAction {
                        kind: CCAction.Choice
                        required property real modelData
                        required property int index
                        objectName: "motion-speed-" + modelData
                        Layout.preferredWidth: speeds.tileWidth
                        Layout.minimumWidth: 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: speeds.tileHeight
                        Layout.fillHeight: true
                        active: Math.abs(Theme.motionSpeed - modelData) < 0.001
                        Accessible.checkable: true
                        Accessible.checked: active
                        keyboardFocused: page.gridNavigation.isFocused(speeds, index)
                        text: modelData + "×"
                        onClicked: Theme.setMotionSpeed(modelData)
                    }
                }
            }

            HelpText {
                text: I18n.t("0,5× медленнее; 2× быстрее. Без движения скорость не влияет на переходы.",
                             "0.5× is slower; 2× is faster. Speed has no effect in reduced motion.")
            }

            CCAction {
                id: resetButton
                kind: CCAction.Link
                objectName: "motion-reset"
                width: Math.min(parent.width, Math.round(285 * FontConfig.scale))
                height: Math.max(40, Math.round(36 * FontConfig.scale))
                text: I18n.t("Сбросить настройки анимаций", "Reset animation settings")
                keyboardFocused: page.gridNavigation.isFocused(page.resetGroup, 0)
                onClicked: Theme.resetMotion()
            }
        }

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
    }
}
