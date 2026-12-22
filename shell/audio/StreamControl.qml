pragma ComponentBehavior: Bound
import QtQuick
import ".."

FocusScope {
    id: control
    required property var node
    required property string label
    property bool keyboardFocused: false
    readonly property var audio: node?.audio ?? null
    readonly property real maximum: 1.5
    readonly property real level: audio?.volume ?? 0
    readonly property bool muted: audio?.muted ?? false
    activeFocusOnTab: true
    implicitHeight: contents.implicitHeight + 8
    enabled: !!audio && node.ready !== false

    function setFraction(fraction) {
        if (enabled && Number.isFinite(fraction))
            audio.volume = Math.max(0, Math.min(1, fraction)) * maximum
    }
    function step(direction) { setFraction((level + direction * 0.05) / maximum) }
    function activate() { if (enabled) audio.muted = !muted }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) { step(1); event.accepted = true }
        else if (event.key === Qt.Key_Minus) { step(-1); event.accepted = true }
    }
    Keys.onSpacePressed: activate()
    Accessible.role: Accessible.Slider
    Accessible.name: label + " · " + Math.round(100 * level) + "%"
    Accessible.description: I18n.t("Громкость потока 0–150%", "Stream volume 0–150%")
    Accessible.onIncreaseAction: step(1)
    Accessible.onDecreaseAction: step(-1)

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        radius: 5
        border.color: control.activeFocus || control.keyboardFocused ? Theme.accent : "transparent"
    }
    Column {
        id: contents
        x: 4; y: 4
        width: Math.max(0, control.width - 8)
        spacing: 2
        Row {
            width: parent.width
            spacing: 6
            Item {
                width: 24; height: Math.max(24, title.implicitHeight)
                Accessible.role: Accessible.Button
                Accessible.name: (control.muted ? I18n.t("Включить звук: ", "Unmute: ")
                                                : I18n.t("Выключить звук: ", "Mute: ")) + control.label
                Accessible.onPressAction: control.activate()
                Text {
                    anchors.centerIn: parent
                    text: control.muted ? "󰝟" : control.node?.isSink ? "󰍬" : "󰎈"
                    color: control.muted ? Theme.red : Theme.accent
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(14 * FontConfig.scale)
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: control.activate()
                }
            }
            Text {
                id: title
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - percent.implicitWidth - 36)
                textFormat: Text.PlainText
                text: (control.node?.isSink ? I18n.t("Запись", "Capture") : I18n.t("Вывод", "Playback")) + " · " + control.label
                color: Theme.fg
                font.family: FontConfig.family
                font.pixelSize: Math.round(11 * FontConfig.scale)
                elide: Text.ElideRight
            }
            Text {
                id: percent
                anchors.verticalCenter: parent.verticalCenter
                text: control.audio ? Math.round(100 * control.level) + "%" : "—"
                color: Theme.fgMuted
                font.family: FontConfig.family
                font.pixelSize: Math.round(11 * FontConfig.scale)
            }
        }
        Item {
            id: slider
            width: parent.width; height: 18
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width; height: 5; radius: 2.5
                color: Theme.bg
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, control.level / control.maximum))
                    height: parent.height; radius: parent.radius
                    color: control.muted ? Theme.fgMuted : Theme.accent2
                }
                // Unity mark: the final third is intentional amplification.
                Rectangle { x: (parent.width - width) / control.maximum; width: 1; height: parent.height; color: Theme.fgMuted }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => control.setFraction(mouse.x / Math.max(1, width))
                onPositionChanged: mouse => { if (pressed) control.setFraction(mouse.x / Math.max(1, width)) }
                onWheel: wheel => { if (wheel.angleDelta.y) control.step(wheel.angleDelta.y > 0 ? 1 : -1) }
            }
        }
    }
}
