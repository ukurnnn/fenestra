pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../.."
import "../../menuparts" as PopupParts

Rectangle {
    id: hero
    required property var cc
    property var focusedItem
    readonly property var player: cc.player
    readonly property bool controllable: !!player && player.canControl !== false
    readonly property var actions: [prev, play, next, open].filter(button => button.visible && button.enabled)
    readonly property int pad: 14
    readonly property bool wide: width >= Math.round(510 * FontConfig.scale)
    readonly property string artist: cc.mediaArtist.trim()
    readonly property string album: (player?.trackAlbum || "").trim()
    readonly property string byline: [artist, album !== artist ? album : ""].filter(Boolean).join("  ·  ")
    readonly property color ink: Theme.readableInk(Theme.fg, color)
    readonly property color softInk: Theme.readableInk(Theme.fgMuted, color)
    objectName: "cc-media"
    radius: Theme.tileRadius
    // A translucent white chip has high RGB luminance but renders dark over glass.
    // Use an opaque local surface for stable media text/artwork contrast.
    color: Qt.tint(Theme.glassEnabled ? Theme.surface : Theme.chipFill, Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, .08))
    implicitHeight: body.implicitHeight + 2 * pad

    component Control: Rectangle {
        id: control
        required property string label
        property string symbol: ""
        property bool primary: false
        signal invoked()
        function activate() { if (visible && enabled) invoked() }
        implicitHeight: Math.round(32 * Theme.popupWidthScale)
        implicitWidth: symbol ? implicitHeight : content.implicitWidth + 18
        radius: Math.min(height / 2, Theme.tileRadius)
        color: Theme.glassEnabled ? (primary && enabled ? Theme.tileSelectedFill : Theme.bg)
            : primary && enabled ? Theme.accentButton(hit.containsMouse)
                                  : (hit.containsMouse && enabled ? Theme.chipFillHover : Theme.bg)
        opacity: enabled ? 1 : .53
        border.width: hero.focusedItem === control ? Theme.focusWidth : 0
        border.color: Theme.accent2
        Text {
            id: content
            anchors.centerIn: parent
            text: control.symbol || control.label
            textFormat: Text.PlainText
            color: Theme.glassEnabled && control.primary && control.enabled ? Theme.tileSelectedInk
                : Theme.readableInk(control.primary && control.enabled ? Theme.accentInk : Theme.fg, control.color)
            font.family: FontConfig.family; font.pixelSize: Math.round((control.symbol ? 16 : 11) * FontConfig.scale)
        }
        PopupParts.BarPopupAction {
            id: hit
            label: control.label
            onTriggered: control.activate()
        }
    }

    GridLayout {
        id: body
        x: hero.pad; y: hero.pad
        width: Math.max(1, hero.width - 2 * hero.pad)
        columns: hero.wide ? 2 : 1
        columnSpacing: 12; rowSpacing: 9
        RowLayout {
            Layout.fillWidth: true; spacing: 13
            Rectangle {
                Layout.preferredWidth: Math.round((hero.player ? 65 : 42) * Theme.popupWidthScale)
                Layout.preferredHeight: Layout.preferredWidth
                radius: 8; color: Theme.glassEnabled ? Theme.surface1 : Theme.chipFill
                Text {
                    anchors.centerIn: parent; text: "♫"; color: Theme.readableInk(Theme.accent, parent.color)
                    font.pixelSize: Math.round(24 * FontConfig.scale)
                    visible: art.status !== Image.Ready
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source: hero.cc.mediaArt
                    sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true; visible: status === Image.Ready
                }
            }
            ColumnLayout {
                Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 3
                Text {
                    objectName: "cc-media-source"
                    Layout.fillWidth: true
                    text: [hero.cc.mediaPlaying ? I18n.t("Сейчас играет", "Now playing") : I18n.t("Медиа", "Media"),
                           hero.player?.identity || ""].filter(Boolean).join("  ·  ")
                    textFormat: Text.PlainText; color: Theme.readableInk(Theme.accent, hero.color)
                    font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                    elide: Text.ElideRight
                }
                Text {
                    objectName: "cc-media-title"
                    Layout.fillWidth: true
                    text: hero.cc.mediaTitle || (hero.player ? I18n.t("Трек не выбран", "No track selected")
                                                             : I18n.t("Нет активного плеера", "No active player"))
                    textFormat: Text.PlainText; color: hero.ink
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere; maximumLineCount: 2; elide: Text.ElideRight
                    font.family: FontConfig.family; font.pixelSize: Math.round(17 * FontConfig.scale); font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: hero.byline
                    textFormat: Text.PlainText; color: hero.softInk
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere; maximumLineCount: 2; elide: Text.ElideRight
                    font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale)
                }
            }
        }
        GridLayout {
            Layout.fillWidth: !hero.wide
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            columns: hero.wide ? 3 : 5
            columnSpacing: 4; rowSpacing: 5
            Control {
                id: prev; objectName: "cc-media-prev"; label: I18n.t("Предыдущий трек", "Previous track"); symbol: "󰒮"
                visible: !!hero.player; enabled: hero.controllable && hero.player.canGoPrevious !== false
                onInvoked: hero.player.previous()
            }
            Control {
                id: play; objectName: "cc-media-play"; label: hero.cc.mediaPlaying ? I18n.t("Пауза", "Pause") : I18n.t("Воспроизвести", "Play")
                symbol: hero.cc.mediaPlaying ? "󰏤" : "󰐊"; primary: true
                visible: !!hero.player; enabled: hero.controllable && hero.player.canTogglePlaying !== false
                onInvoked: hero.player.togglePlaying()
            }
            Control {
                id: next; objectName: "cc-media-next"; label: I18n.t("Следующий трек", "Next track"); symbol: "󰒭"
                visible: !!hero.player; enabled: hero.controllable && hero.player.canGoNext !== false
                onInvoked: hero.player.next()
            }
            Item { visible: !hero.wide; Layout.row: 0; Layout.column: 3; Layout.fillWidth: true }
            Control {
                Layout.row: hero.wide && hero.player ? 1 : 0
                Layout.column: hero.wide ? 0 : 4
                Layout.columnSpan: hero.wide ? 3 : 1
                Layout.fillWidth: hero.wide; Layout.alignment: Qt.AlignRight
                id: open; objectName: "cc-media-open"; label: I18n.t("Открыть плеер", "Open player")
                onInvoked: hero.cc.openAndClose(hero.cc.playerPopup)
            }
        }
    }
}
