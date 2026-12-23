pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."

// A static, noninteractive shell specimen. Only the theme/typography is live:
// do not start a clock, poll system services or make a fake functional control.
Rectangle {
    id: preview
    implicitHeight: sheet.implicitHeight + 18
    color: Theme.bg
    radius: Theme.tileRadius
    border.color: Theme.overlay
    Accessible.role: Accessible.Graphic
    Accessible.name: I18n.t("Образец бара и панели в выбранной теме", "Sample bar and panel in your selected theme")

    component Label: Text {
        color: Theme.readableInk(Theme.fg, Theme.surface)
        font.family: FontConfig.family
        font.pixelSize: Math.round(11 * FontConfig.scale)
        textFormat: Text.PlainText
        maximumLineCount: 1
        elide: Text.ElideRight
    }

    Column {
        id: sheet
        x: 9; y: 9; width: parent.width - 18
        spacing: 6
        Rectangle {
            width: parent.width
            height: Math.round(23 * FontConfig.scale)
            radius: Theme.materialActive ? height / 2 : Math.min(height / 2, Theme.tileRadius)
            color: Theme.surface
            border.width: Theme.glassEnabled ? 1 : 0
            border.color: Theme.overlay
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 6; anchors.rightMargin: 8
                spacing: 4
                Repeater {
                    model: 3
                    delegate: Rectangle {
                        required property int index
                        Layout.preferredWidth: Math.round(19 * FontConfig.scale)
                        Layout.preferredHeight: Math.round(15 * FontConfig.scale)
                        radius: Theme.materialActive ? height / 2 : 4
                        color: index === 0 ? Theme.accent : Theme.surface1
                        Label {
                            anchors.centerIn: parent
                            text: parent.index + 1
                            color: Theme.readableInk(parent.index === 0 ? Theme.accentInk : Theme.fg, parent.color)
                            font.pixelSize: Math.round(9 * FontConfig.scale)
                        }
                    }
                }
                Label {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    horizontalAlignment: Text.AlignRight
                    text: I18n.t("Образец", "Sample")
                }
            }
        }
        Rectangle {
            width: parent.width
            implicitHeight: controls.implicitHeight + 14
            radius: Math.min(12, Theme.tileRadius)
            color: Theme.surface
            border.width: Theme.glassEnabled ? 1 : 0
            border.color: Theme.overlay
            Column {
                id: controls
                x: 8; y: 7; width: parent.width - 16
                spacing: 5
                Label {
                    width: parent.width
                    text: I18n.t("Быстрые настройки", "Quick settings")
                    font.bold: true
                }
                RowLayout {
                    width: parent.width
                    spacing: 6
                    Label {
                        text: I18n.t("Звук", "Sound")
                        color: Theme.readableInk(Theme.fgMuted, Theme.surface)
                        font.pixelSize: Math.round(10 * FontConfig.scale)
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredHeight: Math.round(5 * FontConfig.scale)
                        radius: height / 2; color: Theme.surface1
                        Rectangle {
                            height: parent.height; width: parent.width * 0.68
                            radius: parent.radius; color: Theme.accent
                        }
                    }
                }
            }
        }
    }
}
