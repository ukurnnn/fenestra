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

    function batteryIcon(percent) {
        var p = Math.max(0, Math.min(100, percent))
        if (p >= 95) return "󰥈"
        if (p >= 85) return "󰥆"
        if (p >= 75) return "󰥅"
        if (p >= 65) return "󰥄"
        if (p >= 55) return "󰥃"
        if (p >= 45) return "󰥂"
        if (p >= 35) return "󰥁"
        if (p >= 25) return "󰥀"
        if (p >= 15) return "󰤿"
        if (p >= 5)  return "󰤾"
        return "󰥇"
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
        if (visible) refreshBatteries()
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

    component VolumeChannel: ColumnLayout {
        id: channel
        required property var audio
        required property string deviceName
        required property string section
        required property string icon
        required property string mutedIcon
        required property color tint
        spacing: 4

        function setLevel(value) {
            if (audio && Number.isFinite(value)) audio.volume = Math.max(0, Math.min(1, value))
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Item {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                Text {
                    anchors.centerIn: parent
                    text: channel.audio?.muted ? channel.mutedIcon : channel.icon
                    color: !channel.audio ? Theme.fgMuted : channel.audio.muted ? Theme.red : channel.tint
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(16 * FontConfig.scale)
                }
                PopupParts.BarPopupAction {
                    label: (channel.audio?.muted ? I18n.t("Включить звук: ", "Unmute: ")
                                                 : I18n.t("Выключить звук: ", "Mute: ")) + channel.section
                    enabled: !!channel.audio
                    onTriggered: channel.audio.muted = !channel.audio.muted
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: channel.audio ? channel.deviceName : I18n.t("Нет устройства", "No device")
                    color: Theme.fg
                    elide: Text.ElideRight
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(12 * FontConfig.scale)
                }
                Text {
                    Layout.fillWidth: true
                    text: channel.section
                    elide: Text.ElideRight
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(10 * FontConfig.scale)
                }
            }

            Text {
                text: channel.audio ? Math.round(channel.audio.volume * 100) + "%" : "—"
                color: Theme.fgMuted
                font.family: FontConfig.family
                font.pixelSize: Math.round(12 * FontConfig.scale)
            }
        }

        Item {
            id: slider
            Layout.fillWidth: true
            implicitHeight: 26
            enabled: !!channel.audio
            activeFocusOnTab: enabled
            opacity: enabled ? 1 : Theme.disabledOpacity
            Accessible.role: Accessible.Slider
            Accessible.name: channel.section + (channel.audio ? " · " + Math.round(channel.audio.volume * 100) + "%" : "")
            Accessible.onIncreaseAction: channel.setLevel(channel.audio.volume + 0.05)
            Accessible.onDecreaseAction: channel.setLevel(channel.audio.volume - 0.05)
            Keys.onLeftPressed: channel.setLevel(channel.audio.volume - 0.05)
            Keys.onRightPressed: channel.setLevel(channel.audio.volume + 0.05)
            Keys.onUpPressed: channel.setLevel(channel.audio.volume + 0.05)
            Keys.onDownPressed: channel.setLevel(channel.audio.volume - 0.05)
            Rectangle {
                anchors.fill: parent
                color: "transparent"
                radius: 5
                border.color: parent.activeFocus ? Theme.accent : "transparent"
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width; height: 6; radius: height / 2
                color: Theme.bg
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, channel.audio?.volume ?? 0))
                    height: parent.height; radius: height / 2
                    color: channel.audio?.muted ? Theme.fgMuted : channel.tint
                    Behavior on width { enabled: !drag.pressed; NumberAnimation { duration: Theme.motionFeedback } }
                }
            }
            MouseArea {
                id: drag
                anchors.fill: parent
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => channel.setLevel(mouse.x / Math.max(1, width))
                onPositionChanged: mouse => { if (pressed) channel.setLevel(mouse.x / Math.max(1, width)) }
                onWheel: wheel => {
                    if (wheel.angleDelta.y) channel.setLevel(channel.audio.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
                }
            }
        }
    }

    CloseHandler {
        target: root
    }

    BarPopupSurface {
        id: card
        host: root
        preferredWidth: 360
        preferredHeight: Math.min(contentCol.implicitHeight + 2 * Theme.popupInset, 420 * Theme.popupWidthScale)

        MouseArea { anchors.fill: parent; onClicked: {} }

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: Theme.popupInset
            clip: true
            contentWidth: width
            contentHeight: contentCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: contentCol
                width: flick.width
                spacing: 14

                Row {
                    width: parent.width
                    spacing: 8

                    Text {
                        text: "󰕾"
                        color: Theme.accent
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((16) * FontConfig.scale)}

                    Text {
                        text: I18n.t("Звук", "Sound")
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((15) * FontConfig.scale)
                        font.bold: true
                    }
                }

                AudioWidgets.AudioAvailability {
                    width: parent.width
                    hasEndpoints: !!root.sink || !!root.source || root.outputNodes().length > 0 || root.inputNodes().length > 0
                }

                // Output volume
                Rectangle {
                    width: parent.width
                    radius: Theme.tileRadius
                    color: Theme.chipFill
                    implicitHeight: outCol.implicitHeight + 20

                    Column {
                        id: outCol
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        VolumeChannel {
                            width: parent.width
                            audio: root.sinkAudio
                            deviceName: root.nodeName(root.sink)
                            section: I18n.t("Вывод", "Output")
                            icon: "󰕾"
                            mutedIcon: "󰝟"
                            tint: Theme.accent
                        }

                        Column {
                            width: parent.width
                            spacing: 4
                            visible: root.headphoneBatteries.length > 0

                            Repeater {
                                model: root.headphoneBatteries

                                delegate: Row {
                                    id: batteryRow
                                    required property var modelData
                                    width: outCol.width
                                    spacing: 8

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.batteryIcon(batteryRow.modelData.percent)
                                        color: root.batteryColor(batteryRow.modelData.percent)
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round((14) * FontConfig.scale)}

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 90
                                        text: batteryRow.modelData.name
                                        color: Theme.fg
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round((11) * FontConfig.scale)
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: batteryRow.modelData.percent + "%"
                                        color: Theme.fgMuted
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round((11) * FontConfig.scale)}
                                }
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: 10
                            visible: root.outputNodes().length > 0

                            Item {
                                width: parent.width
                                height: outTiles.tileRows * outTiles.tileH + Math.max(0, outTiles.tileRows - 1) * 10

                                GridLayout {
                                    id: outTiles
                                    anchors.top: parent.top
                                    width: parent.width
                                    readonly property int tileW: Math.max(1, Math.min(width, Math.round(100 * Theme.popupWidthScale)))
                                    readonly property int tileH: Math.round(64 * Theme.popupWidthScale)
                                    readonly property int gap: 10
                                    readonly property int cols: Math.max(1, Math.min(outRep.count, Math.floor((width + gap) / (tileW + gap))))
                                    readonly property int tileRows: Math.ceil(outRep.count / cols)
                                    columns: cols
                                    columnSpacing: gap
                                    rowSpacing: gap

                                    Repeater {
                                        id: outRep
                                        model: root.outputNodes()

                                        delegate: Rectangle {
                                            id: sinkTile
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: outTiles.tileH
                                            radius: Theme.tileRadius
                                            color: Theme.tileFill(root.sink === sinkTile.modelData, devMouse.containsMouse)
                                            border.color: Theme.chipFillHover
                                            border.width: 1
                                            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                            Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                            Column {
                                                anchors.centerIn: parent
                                                width: Math.max(1, parent.width - 12)
                                                spacing: 4

                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: (root.sink && root.sink === sinkTile.modelData) ? "󰄬" : "󰓃"
                                                    color: Theme.tileInk(root.sink === sinkTile.modelData, devMouse.containsMouse, true, sinkTile.color)
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((14) * FontConfig.scale)}

                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    width: parent.width
                                                    horizontalAlignment: Text.AlignHCenter
                                                    textFormat: Text.PlainText
                                                    text: root.nodeName(sinkTile.modelData)
                                                    color: Theme.tileInk(root.sink === sinkTile.modelData, devMouse.containsMouse, false, sinkTile.color)
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((10) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            PopupParts.BarPopupAction {
                                                label: root.nodeName(sinkTile.modelData)
                                                id: devMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onTriggered: root.setDefaultSink(sinkTile.modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Input / mic
                Rectangle {
                    width: parent.width
                    radius: Theme.tileRadius
                    color: Theme.chipFill
                    implicitHeight: inCol.implicitHeight + 20

                    Column {
                        id: inCol
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        VolumeChannel {
                            width: parent.width
                            audio: root.sourceAudio
                            deviceName: root.nodeName(root.source)
                            section: I18n.t("Микрофон", "Microphone")
                            icon: "󰍬"
                            mutedIcon: "󰍭"
                            tint: Theme.green
                        }

                        Column {
                            width: parent.width
                            spacing: 10
                            visible: root.inputNodes().length > 0

                            Item {
                                width: parent.width
                                height: inTiles.tileRows * inTiles.tileH + Math.max(0, inTiles.tileRows - 1) * 10

                                GridLayout {
                                    id: inTiles
                                    anchors.top: parent.top
                                    width: parent.width
                                    readonly property int tileW: Math.max(1, Math.min(width, Math.round(100 * Theme.popupWidthScale)))
                                    readonly property int tileH: Math.round(64 * Theme.popupWidthScale)
                                    readonly property int gap: 10
                                    readonly property int cols: Math.max(1, Math.min(inRep.count, Math.floor((width + gap) / (tileW + gap))))
                                    readonly property int tileRows: Math.ceil(inRep.count / cols)
                                    columns: cols
                                    columnSpacing: gap
                                    rowSpacing: gap

                                    Repeater {
                                        id: inRep
                                        model: root.inputNodes()

                                        delegate: Rectangle {
                                            id: sourceTile
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: inTiles.tileH
                                            radius: Theme.tileRadius
                                            color: Theme.tileFill(root.source === sourceTile.modelData, inDevMouse.containsMouse)
                                            border.color: Theme.chipFillHover
                                            border.width: 1
                                            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                            Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                            Column {
                                                anchors.centerIn: parent
                                                width: Math.max(1, parent.width - 12)
                                                spacing: 4

                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: (root.source && root.source === sourceTile.modelData) ? "󰄬" : "󰍬"
                                                    color: Theme.tileInk(root.source === sourceTile.modelData, inDevMouse.containsMouse, true, sourceTile.color)
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((14) * FontConfig.scale)}

                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    width: parent.width
                                                    horizontalAlignment: Text.AlignHCenter
                                                    textFormat: Text.PlainText
                                                    text: root.nodeName(sourceTile.modelData)
                                                    color: Theme.tileInk(root.source === sourceTile.modelData, inDevMouse.containsMouse, false, sourceTile.color)
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((10) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            PopupParts.BarPopupAction {
                                                label: root.nodeName(sourceTile.modelData)
                                                id: inDevMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onTriggered: root.setDefaultSource(sourceTile.modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                }

                Rectangle {
                    width: parent.width
                    radius: Theme.tileRadius
                    color: Theme.chipFill
                    implicitHeight: appCol.implicitHeight + 20

                    Column {
                        id: appCol
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        Text {
                            text: I18n.t("Приложения", "Applications")
                            color: Theme.fg
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((12) * FontConfig.scale)
                            font.bold: true
                        }

                        StatusMessage {
                            width: parent.width
                            visible: root.streamNodes().length === 0
                            compact: true
                            centered: false
                            title: I18n.t("Нет активных потоков", "No active streams")
                        }

                        Repeater {
                            model: root.streamNodes()

                            delegate: AudioWidgets.StreamControl {
                                required property var modelData
                                required property int index
                                width: appCol.width
                                height: implicitHeight
                                node: modelData
                                label: root.streamLabel(modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
