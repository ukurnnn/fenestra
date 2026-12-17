import QtQuick

// Единое пустое состояние / сообщение об ошибке.
// kind: "empty" (по умолчанию), "error", "info".
Item {
    id: root

    property string icon: ""
    property string title: ""
    property string hint: ""
    property string kind: "empty"
    property bool compact: false
    property bool centered: true
    property int iconSize: 0
    property int maxWidth: 0

    readonly property color accentColor: kind === "error"
        ? Theme.red
        : (kind === "info" ? Theme.accent : Theme.fgMuted)

    implicitWidth: root.centered ? col.width : col.implicitWidth
    implicitHeight: col.implicitHeight

    Column {
        id: col
        width: root.centered
            ? (root.maxWidth > 0 ? Math.min(col.implicitWidth, root.maxWidth) : col.implicitWidth)
            : root.width
        spacing: root.compact ? 2 : 6

        Text {
            anchors.horizontalCenter: root.centered ? parent.horizontalCenter : undefined
            visible: root.icon !== ""
            text: root.icon
            color: root.accentColor
            font.family: FontConfig.family
            font.pixelSize: Math.round((root.iconSize > 0 ? root.iconSize : (root.compact ? 16 : 24)) * FontConfig.scale)}

        Text {
            width: parent.width
            visible: root.title !== ""
            text: root.title
            color: root.kind === "error" ? Theme.red : (root.kind === "info" ? Theme.accent : Theme.fgMuted)
            font.family: FontConfig.family
            font.pixelSize: Math.round((root.compact ? 11 : 13) * FontConfig.scale)
            font.bold: root.kind === "error"
            horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
            wrapMode: Text.WordWrap
        }

        Text {
            width: parent.width
            visible: root.hint !== ""
            text: root.hint
            color: Theme.fgMuted
            opacity: 0.85
            font.family: FontConfig.family
            font.pixelSize: Math.round((root.compact ? 9 : 11) * FontConfig.scale)
            horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
            wrapMode: Text.WordWrap
        }
    }
}
