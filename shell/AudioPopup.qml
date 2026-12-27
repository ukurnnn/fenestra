pragma ComponentBehavior: Bound
import QtQuick
import "audio" as AudioWidgets
import "menuparts" as PopupParts
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire
import "AudioGraph.js" as AudioGraph

BarPopupWindow {
    id: root
    interactionItem: card
    interactionRadius: card.effectiveRadius
    WlrLayershell.namespace: "quickshell-audiopopup"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur && !root.nativeBackdropRequested && root.revealProgress > 0 ? card : null; radius: card.radius }
    }

    property var osd: null
    property var sink: Pipewire.defaultAudioSink
    property var sinkAudio: sink ? sink.audio : null
    property var source: Pipewire.defaultAudioSource
    property var sourceAudio: source ? source.audio : null
    property var headphoneBatteries: batteryMonitor.readings
    HeadsetBatteryMonitor {
        id: batteryMonitor
        active: root.visible
        sink: root.sink
    }

    readonly property var nodes: {
        var n = Pipewire.nodes
        if (!n) return []
        var v = n.values !== undefined ? n.values : n
        return v || []
    }

    IpcHandler {
        target: "audiopopup"
        function toggle(): void { root.togglePanel() }
    }

    PwObjectTracker {
        objects: {
            var list = [root.sink, root.source]
            var n = root.nodes || []
            for (let i = 0; i < n.length; i++) list.push(n[i])
            return list
        }
    }

    function batteryColor(percent) {
        if (percent <= 15) return Theme.red
        if (percent <= 30) return Theme.orange
        return Theme.green
    }

    onVisibleChanged: if (visible) selectPage("mixer")

    function nodeName(node) {
        return node?.description || node?.nickname || node?.name || I18n.t("Неизвестное устройство", "Unknown device")
    }

    function outputNodes() { return AudioGraph.outputs(root.nodes) }
    function inputNodes() { return AudioGraph.inputs(root.nodes) }
    function streamNodes() { return AudioGraph.streams(root.nodes) }
    function streamLabel(node) { return AudioGraph.label(node, I18n.t("Приложение", "Application")) }

    function setDefaultSink(node) {
        if (node && node.audio && !node.isStream && node.isSink)
            Pipewire.preferredDefaultAudioSink = node
    }
    function setDefaultSource(node) {
        if (node && node.audio && !node.isStream && !node.isSink)
            Pipewire.preferredDefaultAudioSource = node
    }

    property string page: "mixer"
    readonly property var outputs: outputNodes()
    readonly property var inputs: inputNodes()
    readonly property var streams: streamNodes()
    readonly property bool hasRoutes: !!sink || !!source || outputs.length > 0 || inputs.length > 0

    function selectPage(next) {
        page = next
        flick.contentY = 0
    }

    CloseHandler { target: root }

    BarPopupSurface {
        id: card
        host: root
        readingSurface: true
        preferredWidth: 392
        preferredHeight: Math.min(contentCol.implicitHeight + 2 * Theme.popupInset, 548 * Theme.popupWidthScale)

        Flickable {
            id: flick
            anchors.fill: parent; anchors.margins: Theme.popupInset
            contentWidth: width; contentHeight: contentCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: contentCol
                width: flick.width; spacing: 12

                RowLayout {
                    width: parent.width; spacing: 10
                    Text {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: I18n.t("Звук", "Sound")
                        color: Theme.glassPanelInk
                        font.family: FontConfig.family; font.pixelSize: Math.round(21 * FontConfig.scale)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        Layout.preferredWidth: 34; Layout.preferredHeight: 34
                        radius: height / 2
                        color: closeAction.containsMouse ? Theme.chipFillHover : Theme.chipFill
                        AudioWidgets.SoundGlyph {
                            anchors.centerIn: parent
                            width: 15; height: 15; kind: "close"; ink: Theme.fg
                        }
                        PopupParts.BarPopupAction {
                            id: closeAction
                            label: I18n.t("Закрыть настройки звука", "Close sound controls")
                            onTriggered: root.dismiss()
                        }
                    }
                }

                RowLayout {
                    width: parent.width; spacing: 5
                    Repeater {
                        model: ["mixer", "devices"]
                        delegate: Rectangle {
                            id: tab
                            required property string modelData
                            readonly property bool selected: root.page === modelData
                            readonly property string title: modelData === "mixer" ? I18n.t("Микшер", "Mixer") : I18n.t("Устройства", "Devices")
                            Layout.fillWidth: true; Layout.preferredWidth: 1
                            implicitHeight: Math.max(33, tabContent.implicitHeight + 13)
                            radius: Math.min(height / 2, Theme.tileRadius)
                            color: Theme.tileFill(selected, tabAction.containsMouse)
                            RowLayout {
                                id: tabContent
                                anchors.centerIn: parent
                                spacing: 7
                                AudioWidgets.SoundGlyph {
                                    Layout.preferredWidth: 16; Layout.preferredHeight: 16
                                    kind: tab.modelData === "mixer" ? "mixer" : "route"
                                    ink: Theme.tileInk(tab.selected, tabAction.containsMouse, false, tab.color)
                                }
                                Text {
                                    text: tab.title
                                    font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale)
                                    font.weight: tab.selected ? Font.DemiBold : Font.Normal
                                    color: Theme.tileInk(tab.selected, tabAction.containsMouse, false, tab.color)
                                }
                            }
                            PopupParts.BarPopupAction {
                                id: tabAction
                                objectName: "sound-tab-" + tab.modelData
                                label: tab.title
                                Accessible.role: Accessible.PageTab
                                Accessible.selected: tab.selected
                                onTriggered: root.selectPage(tab.modelData)
                            }
                        }
                    }
                }

                Rectangle {
                    id: unavailable
                    width: parent.width; visible: !root.hasRoutes
                    implicitHeight: missingRow.implicitHeight + 24
                    radius: Theme.tileRadius
                    color: Qt.tint(Theme.bg, Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, .06))
                    RowLayout {
                        id: missingRow
                        x: 12; y: 12; width: Math.max(1, unavailable.width - 24)
                        spacing: 10
                        AudioWidgets.SoundGlyph {
                            Layout.alignment: Qt.AlignTop
                            Layout.preferredWidth: 24; Layout.preferredHeight: 24
                            kind: "headphones"; ink: Theme.fgMuted
                        }
                        AudioWidgets.AudioAvailability {
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            hasEndpoints: root.hasRoutes
                            title: I18n.t("Нет аудиоустройств", "No audio devices")
                            compact: false
                        }
                    }
                }

                Column {
                    id: mixer
                    visible: root.page === "mixer" && (root.hasRoutes || root.streams.length)
                    width: parent.width; spacing: 8

                    AudioWidgets.EndpointCard {
                        objectName: "sound-output-card"
                        width: parent.width; visible: !!root.sinkAudio || root.outputs.length > 0
                        audio: root.sinkAudio; deviceName: root.nodeName(root.sink)
                        section: I18n.t("Выход звука", "Audio output"); kind: "volume"
                        accent: Theme.accent
                    }
                    AudioWidgets.EndpointCard {
                        objectName: "sound-input-card"
                        width: parent.width; visible: !!root.sourceAudio || root.inputs.length > 0
                        audio: root.sourceAudio; deviceName: root.nodeName(root.source)
                        section: I18n.t("Вход звука", "Microphone input"); kind: "microphone"
                        accent: Theme.accent2
                    }

                    RowLayout {
                        width: parent.width
                        height: Math.max(25, implicitHeight)
                        Text {
                            Layout.fillWidth: true
                            text: I18n.t("Приложения", "Applications")
                            color: Theme.glassPanelInk
                            font.family: FontConfig.family; font.pixelSize: Math.round(13 * FontConfig.scale)
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: String(root.streams.length)
                            color: Theme.glassPanelMutedInk; font.family: FontConfig.family
                            font.pixelSize: Math.round(12 * FontConfig.scale)
                        }
                    }
                    Text {
                        width: parent.width; visible: !root.streams.length
                        text: I18n.t("Нет активных аудиопотоков", "No active audio streams")
                        color: Theme.glassPanelMutedInk; font.family: FontConfig.family
                        font.pixelSize: Math.round(12 * FontConfig.scale); wrapMode: Text.Wrap
                    }
                    Repeater {
                        model: mixer.visible ? root.streams : []
                        delegate: AudioWidgets.StreamControl {
                            required property var modelData
                            required property int index
                            objectName: "sound-stream-" + index
                            width: mixer.width; height: implicitHeight
                            node: modelData; label: root.streamLabel(modelData)
                        }
                    }
                }

                Column {
                    width: parent.width; spacing: 12
                    visible: root.page === "devices" && root.hasRoutes
                    AudioWidgets.RouteList {
                        width: parent.width
                        heading: I18n.t("Устройства вывода", "Output devices"); kind: "volume"
                        devices: root.outputs; currentNode: root.sink; labelFor: root.nodeName
                        onChoose: node => root.setDefaultSink(node)
                    }
                    AudioWidgets.RouteList {
                        width: parent.width
                        heading: I18n.t("Устройства ввода", "Input devices"); kind: "microphone"
                        devices: root.inputs; currentNode: root.source; labelFor: root.nodeName
                        onChoose: node => root.setDefaultSource(node)
                    }
                }

                Column {
                    id: batteries
                    width: parent.width; spacing: 5
                    visible: root.headphoneBatteries.length > 0
                    Text {
                        width: parent.width
                        text: I18n.t("Заряд наушников", "Headset battery")
                        color: Theme.glassPanelInk; font.family: FontConfig.family
                        font.pixelSize: Math.round(12 * FontConfig.scale); font.weight: Font.DemiBold
                    }
                    Repeater {
                        model: root.headphoneBatteries
                        delegate: RowLayout {
                            id: batteryRow
                            required property var modelData
                            width: batteries.width; spacing: 8
                            AudioWidgets.SoundGlyph {
                                Layout.preferredWidth: 16; Layout.preferredHeight: 16
                                kind: "headphones"; ink: Theme.readableInk(root.batteryColor(batteryRow.modelData.percent), Theme.bg)
                            }
                            Text {
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                text: batteryRow.modelData.name; textFormat: Text.PlainText
                                elide: Text.ElideRight; color: Theme.glassPanelInk
                                font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale)
                            }
                            Text {
                                text: batteryRow.modelData.percent + "%"
                                color: Theme.glassPanelMutedInk; font.family: FontConfig.family
                                font.pixelSize: Math.round(12 * FontConfig.scale)
                            }
                        }
                    }
                }
            }
        }
    }
}
