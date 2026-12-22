pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire

PopupWindow {
    id: root

    anchor.window: panelWindow
    anchor.gravity: BarConfig.position === "right" ? Edges.Bottom | Edges.Left
                    : BarConfig.position === "bottom" ? Edges.Top | Edges.Right : Edges.Bottom | Edges.Right
    anchor.rect.x: BarConfig.position === "left" ? (panelWindow?.width || 0)
                   : BarConfig.position === "right" ? 0
                   : (anchorItem && panelWindow
        ? Math.max(8, Math.min(panelWindow.width - width - 8,
            anchorItem.mapToItem(panelWindow.contentItem, 0, 0).x + anchorItem.width / 2 - width / 2))
        : (panelWindow ? (panelWindow.width - width) / 2 : 0))
    anchor.rect.y: BarConfig.vertical ? Math.max(0, Math.min((panelWindow?.height || 0) - height,
        anchorItem && panelWindow ? anchorItem.mapToItem(panelWindow.contentItem, 0, 0).y : 0))
        : BarConfig.position === "bottom" ? 0 : (panelWindow?.height || 48)
    anchor.rect.width: 1
    anchor.rect.height: 1

    implicitWidth: 360
    implicitHeight: Math.min(contentCol.implicitHeight + 28, 420)
    visible: false
    color: "transparent"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? card : null; radius: card.radius }
    }

    property var panelWindow: null
    property var anchorItem: null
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
        function toggle(): void { root.visible = !root.visible }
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
        command: ["bash", "-lc",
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
        if (!node) return "Unknown device"
        return node.description || node.nickname || node.name || "Unknown device"
    }

    function isOutputNode(node) {
        if (!node) return false
        var t = (node.type || "").toString()
        var n = (node.name || "").toString().toLowerCase()
        return t.indexOf("Sink") !== -1 || n.indexOf("sink") !== -1
    }

    function isInputNode(node) {
        if (!node) return false
        var t = (node.type || "").toString()
        var n = (node.name || "").toString().toLowerCase()
        return t.indexOf("Source") !== -1 || n.indexOf("source") !== -1
    }

    function outputNodes() {
        var out = []
        var list = root.nodes || []
        for (let i = 0; i < list.length; i++) {
            let n = list[i]
            if (isOutputNode(n) && !isInputNode(n)) out.push(n)
        }
        return out
    }

    function inputNodes() {
        var out = []
        var list = root.nodes || []
        for (let i = 0; i < list.length; i++) {
            let n = list[i]
            if (isInputNode(n) && !isOutputNode(n)) out.push(n)
        }
        return out
    }

    function streamNodes() {
        var out = []
        var list = root.nodes || []
        for (let i = 0; i < list.length; i++) {
            let n = list[i]
            if (!n || !n.audio || !n.isStream) continue
            if (n.isSink || n.isSource) continue
            let name = (n.name || "").toString().toLowerCase()
            if (name.indexOf("monitor") !== -1) continue
            out.push(n)
        }
        return out
    }

    function streamLabel(n) {
        if (!n) return I18n.t("Приложение", "Application")
        try {
            if (n.properties) {
                let p = n.properties
                let app = p["application.name"] || p["node.name"] || ""
                let media = p["media.name"] || ""
                if (app !== "" && media !== "" && app !== media) return app + " · " + media
                if (app !== "") return app
                if (media !== "") return media
            }
        } catch (e) {}
        return n.description || n.nickname || n.name || I18n.t("Приложение", "Application")
    }

    function setDefaultSink(node) {
        if (!node) return
        try {
            if (Pipewire.preferredDefaultAudioSink !== undefined) {
                Pipewire.preferredDefaultAudioSink = node
                return
            }
        } catch (e) {}
        try {
            if (node.isDefault !== undefined) node.isDefault = true
        } catch (e2) {}
    }

    function setDefaultSource(node) {
        if (!node) return
        try {
            if (Pipewire.preferredDefaultAudioSource !== undefined) {
                Pipewire.preferredDefaultAudioSource = node
                return
            }
        } catch (e) {}
        try {
            if (node.isDefault !== undefined) node.isDefault = true
        } catch (e2) {}
    }

    CloseHandler {
        target: root
    }

    GlassSurface {
        id: card
        anchors.fill: parent
        radius: 20
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        opacity: root.visible ? 1 : 0
        scale: root.visible ? 1 : 0.96
        animateColor: true

        Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }
        Behavior on scale { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent; onClicked: {} }

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 14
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

                // Output volume
                Rectangle {
                    width: parent.width
                    radius: 14
                    color: Theme.chipFill
                    implicitHeight: outCol.implicitHeight + 20

                    Column {
                        id: outCol
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        Row {
                            width: parent.width
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.sinkAudio && root.sinkAudio.muted ? "󰝟" : "󰕾"
                                color: root.sinkAudio && root.sinkAudio.muted ? Theme.red : Theme.accent
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((16) * FontConfig.scale)
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.sinkAudio) root.sinkAudio.muted = !root.sinkAudio.muted
                                    }
                                }
                            }

                            Column {
                                width: parent.width - 60
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: root.nodeName(root.sink)
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((12) * FontConfig.scale)
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: I18n.t("Вывод", "Output")
                                    color: Theme.fgMuted
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((10) * FontConfig.scale)}
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.sinkAudio ? Math.round(root.sinkAudio.volume * 100) + "%" : "--"
                                color: Theme.fgMuted
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((12) * FontConfig.scale)}
                        }

                        Item {
                            id: outSlider
                            width: parent.width
                            height: 18
                            property bool dragging: false

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 6
                                radius: 3
                                color: Theme.bg

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width * Math.max(0, Math.min(1, root.sinkAudio ? root.sinkAudio.volume : 0))
                                    height: parent.height
                                    radius: 3
                                    color: root.sinkAudio && root.sinkAudio.muted ? Theme.fgMuted : Theme.accent
                                    Behavior on width { NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutQuad } }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPressed: (mouse) => {
                                    outSlider.dragging = true
                                    if (root.sinkAudio) root.sinkAudio.volume = Math.max(0, Math.min(1, mouse.x / outSlider.width))
                                }
                                onPositionChanged: (mouse) => {
                                    if (pressed && root.sinkAudio)
                                        root.sinkAudio.volume = Math.max(0, Math.min(1, mouse.x / outSlider.width))
                                }
                                onReleased: outSlider.dragging = false
                                onWheel: (wheel) => {
                                    if (!root.sinkAudio) return
                                    var step = 0.05
                                    root.sinkAudio.volume = Math.max(0, Math.min(1, root.sinkAudio.volume + (wheel.angleDelta.y > 0 ? step : -step)))
                                }
                            }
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
                                    readonly property int tileW: 100
                                    readonly property int tileH: 64
                                    readonly property int gap: 10
                                    readonly property int cols: Math.max(1, Math.min(outRep.count, Math.floor((width + gap) / (tileW + gap))))
                                    readonly property int tileRows: Math.ceil(outRep.count / cols)
                                    columns: cols
                                    columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                                    rowSpacing: gap

                                    Repeater {
                                        id: outRep
                                        model: root.outputNodes()

                                        delegate: Rectangle {
                                            id: sinkTile
                                            required property var modelData
                                            width: 100
                                            height: 64
                                            radius: 14
                                            color: (root.sink && root.sink === sinkTile.modelData) ? Theme.emphasis(true, false, false) : (devMouse.containsMouse ? Theme.hoverButton() : Theme.chipFillHover)
                                            border.color: Theme.chipFillHover
                                            border.width: 1
                                            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                            Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                            Column {
                                                anchors.centerIn: parent
                                                width: 88
                                                spacing: 4

                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: (root.sink && root.sink === sinkTile.modelData) ? "󰄬" : "󰓃"
                                                    color: ((root.sink && root.sink === sinkTile.modelData) || devMouse.containsMouse) ? Theme.accentInk : Theme.fgMuted
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((14) * FontConfig.scale)}

                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    width: 88
                                                    horizontalAlignment: Text.AlignHCenter
                                                    text: root.nodeName(sinkTile.modelData)
                                                    color: ((root.sink && root.sink === sinkTile.modelData) || devMouse.containsMouse) ? Theme.accentInk : Theme.fg
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((10) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: devMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.setDefaultSink(sinkTile.modelData)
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
                    radius: 14
                    color: Theme.chipFill
                    implicitHeight: inCol.implicitHeight + 20

                    Column {
                        id: inCol
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        Row {
                            width: parent.width
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.sourceAudio && root.sourceAudio.muted ? "󰍭" : "󰍬"
                                color: root.sourceAudio && root.sourceAudio.muted ? Theme.red : Theme.accent
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((16) * FontConfig.scale)
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.sourceAudio) {
                                            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_SOURCE@", "toggle"])
                                        }
                                    }
                                }
                            }

                            Column {
                                width: parent.width - 60
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: root.nodeName(root.source)
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((12) * FontConfig.scale)
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: I18n.t("Микрофон", "Microphone")
                                    color: Theme.fgMuted
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((10) * FontConfig.scale)}
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.sourceAudio ? Math.round(root.sourceAudio.volume * 100) + "%" : "--"
                                color: Theme.fgMuted
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((12) * FontConfig.scale)}
                        }

                        Item {
                            id: inSlider
                            width: parent.width
                            height: 18

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 6
                                radius: 3
                                color: Theme.bg

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width * Math.max(0, Math.min(1, root.sourceAudio ? root.sourceAudio.volume : 0))
                                    height: parent.height
                                    radius: 3
                                    color: root.sourceAudio && root.sourceAudio.muted ? Theme.fgMuted : Theme.green
                                    Behavior on width { NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutQuad } }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPressed: (mouse) => {
                                    if (root.sourceAudio) root.sourceAudio.volume = Math.max(0, Math.min(1, mouse.x / inSlider.width))
                                }
                                onPositionChanged: (mouse) => {
                                    if (pressed && root.sourceAudio)
                                        root.sourceAudio.volume = Math.max(0, Math.min(1, mouse.x / inSlider.width))
                                }
                                onWheel: (wheel) => {
                                    if (!root.sourceAudio) return
                                    var step = 0.05
                                    root.sourceAudio.volume = Math.max(0, Math.min(1, root.sourceAudio.volume + (wheel.angleDelta.y > 0 ? step : -step)))
                                }
                            }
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
                                    readonly property int tileW: 100
                                    readonly property int tileH: 64
                                    readonly property int gap: 10
                                    readonly property int cols: Math.max(1, Math.min(inRep.count, Math.floor((width + gap) / (tileW + gap))))
                                    readonly property int tileRows: Math.ceil(inRep.count / cols)
                                    columns: cols
                                    columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                                    rowSpacing: gap

                                    Repeater {
                                        id: inRep
                                        model: root.inputNodes()

                                        delegate: Rectangle {
                                            id: sourceTile
                                            required property var modelData
                                            width: 100
                                            height: 64
                                            radius: 14
                                            color: (root.source && root.source === sourceTile.modelData) ? Theme.emphasis(true, false, false) : (inDevMouse.containsMouse ? Theme.hoverButton() : Theme.chipFillHover)
                                            border.color: Theme.chipFillHover
                                            border.width: 1
                                            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                            Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                            Column {
                                                anchors.centerIn: parent
                                                width: 88
                                                spacing: 4

                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: (root.source && root.source === sourceTile.modelData) ? "󰄬" : "󰍬"
                                                    color: ((root.source && root.source === sourceTile.modelData) || inDevMouse.containsMouse) ? Theme.accentInk : Theme.fgMuted
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((14) * FontConfig.scale)}

                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    width: 88
                                                    horizontalAlignment: Text.AlignHCenter
                                                    text: root.nodeName(sourceTile.modelData)
                                                    color: ((root.source && root.source === sourceTile.modelData) || inDevMouse.containsMouse) ? Theme.accentInk : Theme.fg
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((10) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: inDevMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.setDefaultSource(sourceTile.modelData)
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
                    radius: 14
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

                            delegate: Column {
                                id: streamRow
                                required property var modelData
                                width: appCol.width
                                spacing: 4

                                Row {
                                    width: parent.width
                                    spacing: 8

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: (streamRow.modelData.audio && streamRow.modelData.audio.muted) ? "󰝟" : "󰎈"
                                        color: (streamRow.modelData.audio && streamRow.modelData.audio.muted) ? Theme.red : Theme.accent
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round((14) * FontConfig.scale)
                                        MouseArea {
                                            anchors.fill: parent
                                            anchors.margins: -6
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (streamRow.modelData.audio) streamRow.modelData.audio.muted = !streamRow.modelData.audio.muted
                                            }
                                        }
                                    }

                                    Text {
                                        width: parent.width - 70
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.streamLabel(streamRow.modelData)
                                        color: Theme.fg
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round((11) * FontConfig.scale)
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 40
                                        horizontalAlignment: Text.AlignRight
                                        text: streamRow.modelData.audio ? Math.round(streamRow.modelData.audio.volume * 100) + "%" : "--"
                                        color: Theme.fgMuted
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round((11) * FontConfig.scale)}
                                }

                                Item {
                                    width: parent.width
                                    height: 16

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width
                                        height: 5
                                        radius: 3
                                        color: Theme.bg

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width * Math.max(0, Math.min(1.5, streamRow.modelData.audio ? streamRow.modelData.audio.volume : 0))
                                            height: parent.height
                                            radius: 3
                                            color: (streamRow.modelData.audio && streamRow.modelData.audio.muted) ? Theme.fgMuted : Theme.accent2
                                            Behavior on width { NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutQuad } }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: (mouse) => {
                                            if (streamRow.modelData.audio) streamRow.modelData.audio.volume = Math.max(0, Math.min(1.5, mouse.x / width))
                                        }
                                        onPositionChanged: (mouse) => {
                                            if (pressed && streamRow.modelData.audio)
                                                streamRow.modelData.audio.volume = Math.max(0, Math.min(1.5, mouse.x / width))
                                        }
                                        onWheel: (wheel) => {
                                            if (!streamRow.modelData.audio) return
                                            var step = 0.05
                                            streamRow.modelData.audio.volume = Math.max(0, Math.min(1.5, streamRow.modelData.audio.volume + (wheel.angleDelta.y > 0 ? step : -step)))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
