pragma ComponentBehavior: Bound
import QtQuick
import "."

// A descriptor can select a branch, never a QML type, expression, URL or process.
Rectangle {
    id: card
    required property var widget
    implicitHeight: Math.ceil(70 * FontConfig.scale)
    implicitWidth: Math.ceil(216 * FontConfig.scale)
    radius: Theme.tileRadius
    color: Theme.surface
    border.width: 1
    border.color: Theme.surface1
    clip: true

    readonly property string iconGlyph: {
        switch (widget.icon) {
        case "clock": return "◷"
        case "calendar": return "▦"
        case "cpu": return "▣"
        case "memory": return "▤"
        case "bell": return "♢"
        case "moon": return "☾"
        case "star": return "★"
        case "info": return "ⓘ"
        default: return ""
        }
    }
    readonly property real percent: {
        const src = widget.source
        if (src === "system.cpu")
            return SystemStats.cpuHistory.length ? Math.max(0, Math.min(100, SystemStats.cpuUsage)) : -1
        if (src === "system.memory")
            return SystemStats.ramHistory.length ? Math.max(0, Math.min(100, SystemStats.ramUsage)) : -1
        return -1
    }
    readonly property bool statusOn: widget.source === "notifications.dnd" ? NotificationService.dnd
                                        : widget.source === "appearance.mode" && !Theme.materialLight
    readonly property string valueText: {
        if (widget.kind === "text") return widget.text
        if (widget.kind === "icon") return ""
        switch (widget.source) {
        case "clock.time": return Qt.formatTime(ExtensionService.clockValue, "HH:mm")
        case "clock.date": return I18n.dateShort(ExtensionService.clockValue)
        case "system.cpu":
        case "system.memory": return percent < 0 ? "…" : Math.round(percent) + "%"
        case "appearance.mode": return statusOn ? I18n.t("Тёмная", "Dark") : I18n.t("Светлая", "Light")
        case "notifications.dnd": return statusOn ? I18n.t("Вкл.", "On") : I18n.t("Выкл.", "Off")
        default: return ""
        }
    }
    Accessible.role: widget.kind === "progress" ? Accessible.ProgressBar : Accessible.StaticText
    Accessible.name: widget.label + (valueText ? ": " + valueText : "")
    Accessible.description: widget.kind === "icon" ? widget.icon : ""

    Row {
        id: line
        x: Math.round(12 * FontConfig.scale)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, parent.width - 2 * x)
        spacing: Math.round(9 * FontConfig.scale)
        Text {
            id: glyph
            visible: card.iconGlyph.length > 0
            text: card.iconGlyph
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.accent
            font.pixelSize: Math.round(22 * FontConfig.scale)
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, line.width - (glyph.visible ? glyph.width + line.spacing : 0))
            spacing: Math.max(2, Math.round(3 * FontConfig.scale))
            Text {
                width: parent.width
                text: card.widget.label
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.fg
                font.family: FontConfig.family
                font.bold: true
                font.pixelSize: Math.round(13 * FontConfig.scale)
            }
            Row {
                width: parent.width
                visible: card.valueText.length > 0
                spacing: 5
                Rectangle {
                    id: statusDot
                    visible: card.widget.kind === "status"
                    width: 7; height: width; radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: card.statusOn ? Theme.accent : Theme.fgMuted
                }
                Text {
                    width: Math.max(0, parent.width - (statusDot.visible ? statusDot.width + parent.spacing : 0))
                    text: card.valueText
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(13 * FontConfig.scale)
                }
            }
            Rectangle {
                visible: card.widget.kind === "progress"
                width: parent.width
                height: 4; radius: 2
                color: Theme.surface1
                Rectangle {
                    width: parent.width * Math.max(0, card.percent) / 100
                    height: parent.height; radius: 2
                    color: Theme.accent
                }
            }
        }
    }
}
