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
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? card : null; radius: card.radius }
    }

    property var osd: null
    property var sink: Pipewire.defaultAudioSink
    property var sinkAudio: sink ? sink.audio : null
    property var source: Pipewire.defaultAudioSource
    property var sourceAudio: source ? source.audio : null
    property var headphoneBatteries: []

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

    function refreshBatteries() {
        batteryProc.running = true
    }

    Process {
        id: batteryProc
        command: ["bash", "-c",
            "out=''; " +
            "def_sink=$(pactl get-default-sink 2>/dev/null || pactl info 2>/dev/null | awk -F': ' '/Default Sink:/{print $2; exit}'); " +
            "out=$(pactl list sinks 2>/dev/null | awk -v def=\"$def_sink\" ' " +
            "  $1==\"Sink\"{inb=0} " +
            "  $1==\"Name:\"{inb=1; sname=$2; desc=sname; pr=(sname==def?0:1)} " +
            "  inb && $1==\"Description:\"{sub(/^.*Description: /,\"\"); desc=$0} " +
            "  inb && index($0,\"battery\") && $0 ~ /%/{ " +
            "    line=$0; gsub(/^[ \\t]+/,\"\",line); " +
            "    if (match(line,/([0-9]{1,3})%/,m)) pct=m[1]; else pct=\"\"; " +
            "    sub(/:.*/,\"\",line); lbl=line; " +
            "    gsub(/bluetooth\\\\.battery\\\\.percentage|\\\\.percentage|\\\\.battery/,\"\",lbl); " +
            "    gsub(/[_\\\\.]+/,\" \",lbl); gsub(/^[ \\t]+|[ \\t]+$/,\"\",lbl); " +
            "    if (lbl==\"\") lbl=\"Battery\"; " +
            "    if (pct!=\"\") print pr \"\\t\" desc \"\\t\" lbl \"\\t\" pct; " +
            "  } " +
            "' | sort -n | cut -f2-); " +
            "if [ -n \"$out\" ]; then printf '%s\\n' \"$out\"; exit 0; fi; " +
            "if command -v headsetcontrol >/dev/null 2>&1; then " +
            "  hc=$(headsetcontrol -b 2>/dev/null || true); " +
            "  pct=$(printf '%s\\n' \"$hc\" | awk 'match($0,/([0-9]{1,3})%/,m){print m[1]; exit}'); " +
            "  if [ -n \"$pct\" ]; then printf '%s\\t%s\\t%s\\n' \"Headset\" \"\" \"$pct\"; exit 0; fi; " +
            "fi; " +
            "for dev in $(upower -e 2>/dev/null); do " +
            "  info=$(upower -i \"$dev\" 2>/dev/null) || continue; " +
            "  pct=$(printf '%s\\n' \"$info\" | awk '/^[[:space:]]*percentage:/{gsub(/%/,\"\",$2); print $2; exit}'); " +
            "  [ -z \"$pct\" ] && continue; " +
            "  model=$(printf '%s\\n' \"$info\" | awk -F: '/^[[:space:]]*model:/{sub(/^[^:]*:/,\"\",$0); gsub(/^[ \\t]+|[ \\t]+$/, \"\", $0); print $0; exit}'); " +
            "  icon=$(printf '%s\\n' \"$info\" | awk -F: '/^[[:space:]]*icon-name:/{sub(/^[^:]*:/,\"\",$0); gsub(/^[ \\t]+|[ \\t]+$/, \"\", $0); print $0; exit}'); " +
            "  np=$(printf '%s\\n' \"$info\" | awk -F: '/^[[:space:]]*native-path:/{sub(/^[^:]*:/,\"\",$0); gsub(/^[ \\t]+|[ \\t]+$/, \"\", $0); print $0; exit}'); " +
            "  low=$(printf '%s' \"$dev $model $icon $np\" | tr '[:upper:]' '[:lower:]'); " +
            "  case \"$low\" in " +
            "    *displaydevice*|*line_power*|*/ac*|*battery_bat*) continue ;; " +
            "  esac; " +
            "  case \"$low\" in " +
            "    *headset*|*headphone*|*earbud*|*airpod*|*buds*|*handsfree*|*audio-head*|*headset_dev*|*audio*) " +
            "      name=\"$model\"; [ -z \"$name\" ] && name=$(basename \"$dev\"); " +
            "      printf '%s\\t%s\\t%s\\n' \"$name\" \"\" \"${pct%.*}\" ;; " +
            "  esac; " +
            "done | awk -F'\\t' '!seen[$1\"\\t\"$3]++'"
        ]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = (this.text || "").trim().split("\n")
                var out = []
                for (let i = 0; i < lines.length; i++) {
                    let line = (lines[i] || "").trim()
                    if (line === "") continue
                    let parts = line.split("\t")
                    let name = (parts[0] || "Headphones").trim()
                    let label = ""
                    let pct = NaN
                    if (parts.length >= 3) {
                        label = (parts[1] || "").trim()
                        pct = parseInt(parts[2])
                    } else {
                        pct = parseInt(parts[1])
                    }
                    if (isNaN(pct)) continue
                    let shownName = label && label !== "" && label.toLowerCase() !== "battery"
                        ? name + " (" + label + ")"
                        : name
                    out.push({ name: shownName, percent: pct })
                }
                root.headphoneBatteries = out
            }
        }
    }

    onVisibleChanged: {
        if (visible) {
            selectPage("mixer")
            refreshBatteries()
        }
    }

    Timer {
        interval: 15000
        running: root.visible
        repeat: true
        onTriggered: root.refreshBatteries()
    }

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
        preferredWidth: 392
        preferredHeight: Math.min(contentCol.implicitHeight + 2 * Theme.popupInset, 548 * Theme.popupWidthScale)

        // Local tint keeps small labels readable over bright or patterned windows.
        Rectangle {
            visible: Theme.glassEnabled
            anchors.fill: parent; anchors.margins: 1
            radius: Math.max(0, card.radius - 1)
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, .73)
        }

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
                        color: Theme.fg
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
                            color: Theme.fg
                            font.family: FontConfig.family; font.pixelSize: Math.round(13 * FontConfig.scale)
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: String(root.streams.length)
                            color: Theme.fgMuted; font.family: FontConfig.family
                            font.pixelSize: Math.round(12 * FontConfig.scale)
                        }
                    }
                    Text {
                        width: parent.width; visible: !root.streams.length
                        text: I18n.t("Нет активных аудиопотоков", "No active audio streams")
                        color: Theme.fgMuted; font.family: FontConfig.family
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
                        color: Theme.fg; font.family: FontConfig.family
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
                                elide: Text.ElideRight; color: Theme.fg
                                font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale)
                            }
                            Text {
                                text: batteryRow.modelData.percent + "%"
                                color: Theme.fgMuted; font.family: FontConfig.family
                                font.pixelSize: Math.round(12 * FontConfig.scale)
                            }
                        }
                    }
                }
            }
        }
    }
}
