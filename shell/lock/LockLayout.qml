pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."

// Presentation only. The session lock owns its password field and PAM; optional
// services inject just a charge level and a playback bit into this view.
Rectangle {
    id: face
    required property string timeLabel
    required property string dateLabel
    property int batteryPercent: -1
    property bool charging: false
    property bool mediaPlaying: false
    readonly property bool compact: height < 540
    readonly property bool wide: width >= 790 && height >= 450
    readonly property real uiScale: Math.max(0.85, Math.min(1.15, width / 1280, height / 720))
    readonly property bool hasBattery: batteryPercent >= 0 && batteryPercent <= 100
    readonly property string statusLabel: [hasBattery ? (charging ? I18n.t("Зарядка", "Charging") : I18n.t("Батарея", "Battery")) + " " + batteryPercent + "%" : "",
        mediaPlaying ? I18n.t("Идёт воспроизведение", "Media playing") : ""].filter(Boolean).join("   ·   ")
    default property alias card: stack.data

    function reveal(item) {
        if (!item || view.height <= 0 || view.contentHeight <= view.height) return
        const top = item.mapToItem(view.contentItem, 0, 0).y
        const bottom = top + item.height
        if (top < view.contentY + 8 || bottom > view.contentY + view.height - 8)
            view.contentY = Math.max(0, Math.min(view.contentHeight - view.height,
                top < view.contentY + 8 ? top - 8 : bottom + 8 - view.height))
    }

    // Always opaque, including Glass. Never sample the unlocked desktop.
    color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 1)
    clip: true

    SeatBackdrop {
        anchors.fill: parent
        base: Theme.materialActive ? Theme.solidBg : Theme.paletteBg
        accent: Theme.materialActive ? Theme.materialPrimary : Theme.paletteAccent
        style: Theme.renderStyle
    }
    SeatBrand {
        id: brand
        visible: !face.compact
        anchors.left: parent.left; anchors.top: parent.top
        anchors.margins: face.width >= 900 ? 34 : 16
        family: FontConfig.family; ink: Theme.readableInk(Theme.fg, face.color)
        accent: Theme.accent
    }

    Flickable {
        id: view
        anchors.fill: parent
        anchors.topMargin: brand.visible ? brand.y + brand.height + 4 : 0
        anchors.bottomMargin: anchors.topMargin
        contentWidth: width
        contentHeight: Math.max(height, stack.implicitHeight + 24)
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        clip: true

        GridLayout {
            id: stack
            columns: face.wide ? 2 : 1
            columnSpacing: face.width > 960 ? 54 : 20
            rowSpacing: face.compact ? 8 : 24
            x: (view.width - width) / 2
            y: Math.max(12, (view.contentHeight - height) / 2)
            width: Math.max(1, Math.min(view.width - 32, face.wide ? 1020 : 460))
            height: implicitHeight
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: face.wide ? 200 : 0
                Layout.preferredWidth: face.wide ? 520 : stack.width
                Layout.alignment: Qt.AlignVCenter
                spacing: face.compact ? 2 : 10
                Text {
                    Layout.fillWidth: true
                    text: face.timeLabel
                    textFormat: Text.PlainText
                    horizontalAlignment: face.wide ? Text.AlignLeft : Text.AlignHCenter
                    font.family: FontConfig.family
                    font.weight: Theme.materialActive ? Font.Medium : Theme.glassEnabled ? Font.Light : Font.Bold
                    font.pixelSize: Math.round((face.wide ? 120 : face.compact ? 36 : 74) * FontConfig.scale)
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 20
                    color: Theme.readableInk(Theme.fg, face.color)
                }
                Text {
                    Layout.fillWidth: true
                    text: face.dateLabel
                    textFormat: Text.PlainText
                    horizontalAlignment: face.wide ? Text.AlignLeft : Text.AlignHCenter
                    wrapMode: Text.Wrap
                    font.family: FontConfig.family
                    font.pixelSize: Math.max(12, Math.round(17 * face.uiScale * FontConfig.scale))
                    color: Theme.readableInk(Theme.fgMuted, face.color)
                }
                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: visible ? 6 : 0
                    visible: face.statusLabel.length > 0
                    text: face.statusLabel
                    textFormat: Text.PlainText
                    horizontalAlignment: face.wide ? Text.AlignLeft : Text.AlignHCenter
                    wrapMode: Text.Wrap
                    font.family: FontConfig.family
                    font.pixelSize: Math.max(11, Math.round(12 * face.uiScale * FontConfig.scale))
                    color: Theme.readableInk(Theme.accent, face.color)
                }
            }
        }
    }
}
