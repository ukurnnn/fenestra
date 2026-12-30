import QtQuick
import Quickshell
import Quickshell.Widgets

Item {
    id: root

    property var win: CompositorService.focusedWindow
    readonly property string appId: win && win.app_id ? String(win.app_id) : ""
    readonly property string rawTitle: win && win.title ? String(win.title) : ""
    readonly property bool hasWindow: rawTitle !== "" || appId !== ""
    readonly property var desktopEntry: findEntry(appId)
    readonly property string appName: {
        if (!hasWindow) return I18n.t("Стол", "Desktop")
        if (desktopEntry && desktopEntry.name) return String(desktopEntry.name)
        return appId !== "" ? prettyAppId(appId) : I18n.t("Окно", "Window")
    }
    readonly property string titleText: cleanTitle(rawTitle)
    readonly property bool hasTitle: titleText !== "" && titleText.toLowerCase() !== appName.toLowerCase()
    readonly property string iconSource: desktopEntry && desktopEntry.icon
                                          ? Quickshell.iconPath(String(desktopEntry.icon), "") : ""
    readonly property string glyph: hasWindow ? appGlyph(appId) : "󰊢"

    readonly property int maxTextWidth: Math.round(72 * FontConfig.scale)

    implicitWidth: contentRow.implicitWidth
    implicitHeight: 28

    function normKey(v) {
        return String(v || "").toLowerCase().replace(/\.desktop$/g, "").replace(/[^a-z0-9]/g, "")
    }

    function prettyAppId(id) {
        var s = String(id || "").replace(/\.desktop$/i, "").replace(/[._-]+/g, " ").trim()
        if (s === "") return I18n.t("Окно", "Window")
        return s.charAt(0).toUpperCase() + s.slice(1)
    }

    function cleanTitle(t) {
        var s = String(t || "").trim()
        if (s === "") return ""
        var names = [appName, appId]
        for (let i = 0; i < names.length; i++) {
            let n = String(names[i] || "").trim()
            if (n === "") continue
            let lower = s.toLowerCase()
            let nl = n.toLowerCase()
            if (lower.endsWith(" — " + nl) || lower.endsWith(" – " + nl) || lower.endsWith(" - " + nl)) {
                s = s.slice(0, s.length - n.length - 3).trim()
                break
            }
        }
        return s
    }

    function findEntry(id) {
        var key = normKey(id)
        if (key === "") return null
        var list = (DesktopEntries.applications && DesktopEntries.applications.values) || []
        for (let i = 0; i < list.length; i++) {
            let entry = list[i]
            if (!entry) continue
            if (normKey(entry.id) === key) return entry
            if (entry.startupWMClass && normKey(entry.startupWMClass) === key) return entry
        }
        return null
    }

    function appGlyph(id) {
        var a = String(id || "").toLowerCase()
        if (a.indexOf("firefox") !== -1) return "󰈹"
        if (a.indexOf("chrom") !== -1 || a.indexOf("brave") !== -1 || a.indexOf("zen") !== -1) return "󰊯"
        if (a.indexOf("telegram") !== -1) return "󰘦"
        if (a.indexOf("discord") !== -1 || a.indexOf("vesktop") !== -1) return "󰙯"
        if (a.indexOf("spotify") !== -1) return "󰓇"
        if (a.indexOf("steam") !== -1) return "󰓓"
        if (a.indexOf("opencode") !== -1 || a.indexOf("code") !== -1) return "󰨞"
        if (a.indexOf("terminal") !== -1 || a.indexOf("kitty") !== -1
                || a.indexOf("alacritty") !== -1 || a.indexOf("foot") !== -1) return "󰞷"
        if (a.indexOf("mpv") !== -1 || a.indexOf("vlc") !== -1) return "󰕼"
        if (a.indexOf("nautilus") !== -1 || a.indexOf("thunar") !== -1
                || a.indexOf("dolphin") !== -1) return "󰉋"
        if (a.indexOf("music") !== -1 || a.indexOf("youtube") !== -1) return "󰝚"
        return "󰖯"
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            radius: 7
            color: root.hasWindow ? Theme.chipFillHover : Theme.chipFill
            border.width: 1
            border.color: root.hasWindow
                          ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                          : Theme.chipFillHover
            Behavior on color { enabled: root.visible && Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }
            Behavior on border.color { enabled: root.visible && Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }

            IconImage {
                id: winIcon
                anchors.fill: parent
                anchors.margins: 3
                source: root.iconSource
                visible: root.iconSource !== "" && winIcon.status !== Image.Error
                asynchronous: true
                mipmap: true
                smooth: true
            }
            Text {
                anchors.centerIn: parent
                visible: root.iconSource === "" || winIcon.status === Image.Error
                text: root.glyph
                color: root.hasWindow ? Theme.accent : Theme.fgMuted
                font.family: FontConfig.family
                font.pixelSize: Math.round((12) * FontConfig.scale)}
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            width: Math.min(root.maxTextWidth, Math.max(appLabel.implicitWidth, titleLabel.implicitWidth))

            Text {
                id: appLabel
                width: parent.width
                text: root.appName
                color: root.hasWindow ? Theme.accent : Theme.fgMuted
                font.family: FontConfig.family
                font.pixelSize: Math.round((10) * FontConfig.scale)
                font.bold: root.hasWindow
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            Text {
                id: titleLabel
                width: parent.width
                visible: root.hasTitle
                text: root.titleText
                color: Theme.fg
                font.family: FontConfig.family
                font.pixelSize: Math.round((10) * FontConfig.scale)
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }
    }
}
