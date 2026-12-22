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
    readonly property real uiScale: Math.max(0.75, Math.min(1.35, width / 1440, height / 900))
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

    // Unmoving edge detail, deliberately kept out of the central reading area.
    Item {
        id: motif
        width: Math.min(face.width * 0.23, face.height * 0.42)
        height: width
        anchors.top: parent.top
        anchors.right: parent.right
        clip: true
        visible: !face.compact && face.width >= 640 && (Theme.glassEnabled || Theme.materialActive)
        Accessible.ignored: true
        Rectangle {
            width: parent.width * 1.7
            height: width
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: width * 0.42
            anchors.verticalCenterOffset: -height * 0.42
            radius: width / 2
            color: Theme.materialActive ? Qt.tint(face.color, Theme.glassTint(Theme.accent, 0.14)) : "transparent"
            border.width: Theme.glassEnabled ? 2 : 0
            border.color: Theme.glassTint(Theme.accent, 0.38)
        }
        Rectangle {
            width: parent.width * 1.15
            height: width
            anchors.right: parent.right
            anchors.rightMargin: -width * 0.57
            anchors.top: parent.top
            anchors.topMargin: -height * 0.54
            radius: width / 2
            color: Theme.materialActive ? face.color : "transparent"
            border.width: Theme.glassEnabled ? 1 : 0
            border.color: Theme.glassTint(Theme.accent, 0.28)
        }
    }

    Flickable {
        id: view
        anchors.fill: parent
        contentWidth: width
        contentHeight: Math.max(height, stack.implicitHeight + 24)
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        clip: true

        ColumnLayout {
            id: stack
            x: (view.width - width) / 2
            y: Math.max(12, (view.contentHeight - height) / 2)
            width: Math.max(1, Math.min(view.width - 24, Math.max(480, 560 * face.uiScale)))
            height: implicitHeight
            spacing: 0

            Text {
                Layout.fillWidth: true
                text: face.timeLabel
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                font.family: FontConfig.family
                font.weight: Theme.materialActive ? Font.Medium : Theme.glassEnabled ? Font.Light : Font.Bold
                font.pixelSize: Math.round((face.compact ? 54 : 86) * face.uiScale * FontConfig.scale)
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 20
                color: Theme.readableInk(Theme.fg, face.color)
            }
            Text {
                Layout.fillWidth: true
                text: face.dateLabel
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.family: FontConfig.family
                font.pixelSize: Math.max(12, Math.round(16 * face.uiScale * FontConfig.scale))
                color: Theme.readableInk(Theme.fgMuted, face.color)
            }
            Text {
                Layout.fillWidth: true
                Layout.topMargin: visible ? 6 : 0
                visible: face.statusLabel.length > 0
                text: face.statusLabel
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.family: FontConfig.family
                font.pixelSize: Math.max(11, Math.round(12 * face.uiScale * FontConfig.scale))
                color: Theme.readableInk(Theme.accent, face.color)
            }
            Item { Layout.preferredHeight: face.compact ? 10 : Math.round(24 * face.uiScale) }
        }
    }
}
