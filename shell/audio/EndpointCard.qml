pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."
import "../menuparts" as PopupParts

Rectangle {
    id: card
    required property var audio
    required property string deviceName
    required property string section
    required property string kind
    required property color accent
    readonly property bool primary: kind === "volume"
    readonly property bool muted: !!audio && audio.muted
    readonly property int percent: audio ? Math.round(audio.volume * 100) : 0
    readonly property color ink: Theme.readableInk(Theme.fg, color)
    readonly property color softInk: Theme.readableInk(Theme.fgMuted, color)
    readonly property color coloredInk: Theme.readableInk(muted ? Theme.red : accent, color)
    readonly property int pad: primary ? 15 : 13
    radius: Theme.tileRadius
    color: Qt.tint(Theme.bg, Qt.rgba(accent.r,accent.g,accent.b,primary ? .14 : .07))
    implicitHeight: body.implicitHeight + 2 * pad
    function setLevel(v) {
        if (audio && Number.isFinite(v)) audio.volume = Math.max(0, Math.min(1, v))
    }
    ColumnLayout {
        id: body
        x: card.pad; y: card.pad
        width: Math.max(1,card.width - 2*card.pad)
        spacing: 5
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Rectangle {
                Layout.preferredWidth: Math.round(38*Theme.popupWidthScale)
                Layout.preferredHeight: Layout.preferredWidth
                radius: height/2
                color: Qt.tint(card.color, Qt.rgba(card.accent.r,card.accent.g,card.accent.b,muteAction.containsMouse ? .32 : .17))
                SoundGlyph {
                    anchors.centerIn: parent
                    width: Math.round(20*Theme.popupWidthScale); height: width
                    kind: card.kind; muted: card.muted
                    ink: Theme.readableInk(card.muted ? Theme.red : card.accent,parent.color)
                }
                PopupParts.BarPopupAction {
                    id: muteAction
                    objectName: "sound-mute-" + card.kind
                    enabled: !!card.audio
                    label: (card.muted ? I18n.t("Включить: ", "Unmute: ") : I18n.t("Выключить: ", "Mute: ")) + card.section
                    onTriggered: card.audio.muted = !card.audio.muted
                }
            }
            ColumnLayout {
                Layout.fillWidth: true; Layout.minimumWidth: 0
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    color: card.muted ? card.coloredInk : card.softInk
                    text: card.section + (card.muted ? I18n.t(" · Выключен", " · Muted") : "")
                    textFormat: Text.PlainText
                    font.family: FontConfig.family; font.pixelSize: Math.round(11*FontConfig.scale)
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: card.audio ? card.deviceName : I18n.t("Нет устройства", "No device")
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    maximumLineCount: 2; elide: Text.ElideRight
                    font.family: FontConfig.family; font.pixelSize: Math.round((card.primary ? 15 : 13)*FontConfig.scale)
                    font.weight: Font.DemiBold
                    color: card.ink
                }
            }
            Text {
                text: card.audio ? card.percent+"%" : "—"
                color: card.muted ? card.softInk : card.coloredInk
                font.family: FontConfig.family
                font.pixelSize: Math.round((card.primary ? 29 : 23)*FontConfig.scale)
                font.weight: Font.DemiBold
            }
        }
        Item {
            id: slider
            objectName: "sound-level-" + card.kind
            Layout.fillWidth: true
            implicitHeight: Math.round(24*Theme.popupWidthScale)
            visible: !!card.audio; enabled: visible
            activeFocusOnTab: enabled
            Accessible.role: Accessible.Slider
            Accessible.name: card.section + ": " + card.percent + "%"
            Accessible.description: card.deviceName
            Accessible.onIncreaseAction: if (enabled) card.setLevel(card.audio.volume + .05)
            Accessible.onDecreaseAction: if (enabled) card.setLevel(card.audio.volume - .05)
            Keys.onLeftPressed: card.setLevel(card.audio.volume - .05)
            Keys.onRightPressed: card.setLevel(card.audio.volume + .05)
            Keys.onDownPressed: card.setLevel(card.audio.volume - .05)
            Keys.onUpPressed: card.setLevel(card.audio.volume + .05)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Home) { card.setLevel(0); event.accepted = true }
                else if (event.key === Qt.Key_End) { card.setLevel(1); event.accepted = true }
            }
            onActiveFocusChanged: if (activeFocus) {
                for (let view=parent; view; view=view.parent) if (view instanceof Flickable) {
                    const relative=mapToItem(view.contentItem,0,0).y
                    if (relative<view.contentY) view.contentY=relative
                    else if (relative+height>view.contentY+view.height) view.contentY=relative+height-view.height
                    break
                }
            }
            Rectangle {
                anchors.fill: parent; radius: 5; color: "transparent"
                border.color: slider.activeFocus ? Theme.accent : "transparent"
                border.width: Theme.focusWidth
            }
            Rectangle {
                id: track
                x: 5; anchors.verticalCenter: parent.verticalCenter
                width: Math.max(1,parent.width-10); height: card.primary ? 6 : 4
                radius: height/2
                color: Qt.tint(card.color,Qt.rgba(card.ink.r,card.ink.g,card.ink.b,.17))
                Rectangle {
                    width: parent.width*Math.max(0,Math.min(1,card.audio?.volume ?? 0))
                    height: parent.height; radius: height/2; color: card.muted ? card.softInk : card.coloredInk
                }
                Rectangle {
                    x: Math.max(0,Math.min(1,card.audio?.volume ?? 0)) * parent.width - width/2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10; height: 10; radius: 5; color: card.muted ? card.softInk : card.coloredInk
                }
            }
            MouseArea {
                anchors.fill: parent; preventStealing: true; cursorShape: Qt.PointingHandCursor
                onPressed: mouse => card.setLevel((mouse.x-track.x)/track.width)
                onPositionChanged: mouse => { if (pressed) card.setLevel((mouse.x-track.x)/track.width) }
                onWheel: wheel => { if (wheel.angleDelta.y) card.setLevel(card.audio.volume+(wheel.angleDelta.y>0 ? .05 : -.05)) }
            }
        }
    }
}
