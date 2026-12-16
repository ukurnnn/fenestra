import QtQuick
import Quickshell
import Quickshell.Widgets

Item {
    id: root

    readonly property var win: NiriService.focusedWindow
    readonly property string appId: win && win.app_id ? String(win.app_id) : ""
    readonly property string title: win && win.title ? String(win.title) : ""
    readonly property bool hasWindow: title !== "" || appId !== ""
    readonly property string shownTitle: hasWindow ? (title !== "" ? title : appId) : "Рабочий стол"
    readonly property var desktopEntry: findEntry(appId)
    readonly property string iconSource: desktopEntry && desktopEntry.icon
                                          ? Quickshell.iconPath(String(desktopEntry.icon), "") : ""
    readonly property string glyph: hasWindow ? appGlyph(appId) : "󰊢"

    implicitWidth: contentRow.implicitWidth
    implicitHeight: 26

    function normKey(v) {
        return String(v || "").toLowerCase().replace(/\.desktop$/g, "").replace(/[^a-z0-9]/g, "")
    }

    function findEntry(id) {
        var key = normKey(id)
        if (key === "") return null
        var list = (DesktopEntries.applications && DesktopEntries.applications.values) || []
        for (var i = 0; i < list.length; i++) {
            var entry = list[i]
            if (!entry) continue
            var eid = normKey(entry.id)
            if (eid === key) return entry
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
        spacing: 7

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 24
            height: 24
            radius: 8
            color: root.hasWindow ? Theme.chipFillHover : Theme.chipFill
            border.width: 1
            border.color: root.hasWindow
                          ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                          : Theme.chipFillHover
            Behavior on color { ColorAnimation { duration: 160 } }
            Behavior on border.color { ColorAnimation { duration: 160 } }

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
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 13
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 140)
            text: root.shownTitle
            color: root.hasWindow ? Theme.fg : Theme.fgMuted
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 12
            font.bold: root.hasWindow
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }
}
