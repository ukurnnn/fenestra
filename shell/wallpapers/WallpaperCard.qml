pragma ComponentBehavior: Bound
import QtQuick
import ".."

// A virtualised gallery delegate. The photo is inset inside its rounded frame
// rather than requiring a per-thumbnail shader or offscreen texture.
Item {
    id: card
    objectName: "wallpaperCard:" + entryPath
    required property var entry
    property bool selected: false
    property bool busy: false
    signal selectRequested(string path)
    signal favoriteRequested(string path)
    signal applyRequested(string path)

    readonly property string entryPath: String(entry?.path || "")
    readonly property string entryName: String(entry?.name || "")
    readonly property bool isFavorite: entry?.favorite === true
    readonly property bool isCurrent: entry?.current === true
    readonly property real uiScale: Math.min(1.5, Math.max(0.8, FontConfig.scale))
    readonly property real inset: Math.round(8 * uiScale)
    readonly property color frameFill: cardArea.containsMouse || favoriteArea.containsMouse
        ? Theme.surface1 : Theme.surface
    readonly property color frameInk: Theme.readableInk(Theme.fg, frameFill)
    readonly property color softLine: Qt.rgba(frameInk.r, frameInk.g, frameInk.b, Theme.glassEnabled ? 0.30 : 0.17)

    Accessible.role: Accessible.ListItem
    Accessible.name: entryName
    Accessible.description: (isCurrent ? I18n.t("Текущие обои", "Current wallpaper") + ". " : "")
        + (isFavorite ? I18n.t("В избранном", "Favorite") + ". " : "")
        + (selected ? I18n.t("Выбрано", "Selected") : "")
    Accessible.onPressAction: if (entryPath) selectRequested(entryPath)

    Rectangle {
        id: frame
        anchors.fill: parent
        radius: Math.round(Theme.tileRadius * card.uiScale)
        color: card.frameFill
        border.width: card.selected ? Math.max(2, Math.round(2 * card.uiScale)) : 1
        border.color: card.selected ? Theme.accent : card.softLine
        scale: !Theme.motionEnabled ? 1 : cardArea.pressed ? 0.975
            : cardArea.containsMouse || favoriteArea.containsMouse ? 1.015 : 1
        transformOrigin: Item.Center
        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionPalette } }
        Behavior on scale { NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

        Rectangle {
            id: thumbnail
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: card.inset
            anchors.bottom: footer.top
            anchors.bottomMargin: 0
            clip: true
            color: Theme.bg

            // Keep the decoded size bounded, even for an 8k image. GridView
            // owns lifetime and only instantiates the visible/cached delegates.
            Image {
                id: photograph
                anchors.fill: parent
                source: String(card.entry?.uri || "")
                asynchronous: true
                cache: false
                sourceSize.width: Math.max(32, Math.min(640, Math.round(width * 1.5)))
                sourceSize.height: Math.max(32, Math.min(480, Math.round(height * 1.5)))
                fillMode: Image.PreserveAspectCrop
                opacity: status === Image.Ready ? 1 : 0
                scale: Theme.motionEnabled && cardArea.containsMouse ? 1.055 : 1
                Behavior on opacity { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
            }
            Text {
                anchors.centerIn: parent
                color: Theme.readableInk(Theme.fgMuted, thumbnail.color)
                font.family: FontConfig.family
                font.pixelSize: Math.round(11 * card.uiScale)
                text: photograph.status === Image.Error ? I18n.t("Нет превью", "No preview")
                    : I18n.t("Загрузка…", "Loading…")
                visible: photograph.status !== Image.Ready
            }

            // The tag is opaque and color-checked so it remains readable over
            // white, black and highly saturated photographs alike.
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.margins: card.inset
                height: Math.round(24 * card.uiScale)
                width: Math.min(currentLabel.implicitWidth + Math.round(15 * card.uiScale),
                    Math.max(0, thumbnail.width - favoriteButton.width - 3 * card.inset))
                radius: height / 2
                visible: card.isCurrent && width >= Math.round(35 * card.uiScale)
                color: Theme.accent
                Text {
                    id: currentLabel
                    anchors.centerIn: parent
                    width: Math.max(0, parent.width - Math.round(12 * card.uiScale))
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: I18n.t("На экране", "On screen")
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(10 * card.uiScale)
                    font.weight: Font.DemiBold
                    color: Theme.readableInk(Theme.accentInk, parent.color)
                }
            }
        }

        Row {
            id: footer
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: card.inset
            anchors.rightMargin: card.inset
            anchors.bottomMargin: Math.round(2 * card.uiScale)
            height: Math.round(34 * card.uiScale)
            spacing: Math.round(8 * card.uiScale)
            Text {
                width: Math.max(0, footer.width - selectionIndicator.width - footer.spacing)
                anchors.verticalCenter: parent.verticalCenter
                text: card.entryName
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: card.frameInk
                font.family: FontConfig.family
                font.pixelSize: Math.round(12 * card.uiScale)
                font.weight: card.selected ? Font.DemiBold : Font.Normal
            }
            Rectangle {
                id: selectionIndicator
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(18 * card.uiScale)
                height: width
                radius: width / 2
                color: card.selected ? Theme.accent : "transparent"
                border.width: 1
                border.color: card.selected ? Theme.accent : card.softLine
                opacity: card.selected || cardArea.containsMouse ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }
                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                Text {
                    anchors.centerIn: parent
                    visible: card.selected
                    text: "✓"
                    color: Theme.readableInk(Theme.accentInk, selectionIndicator.color)
                    font.pixelSize: Math.round(13 * card.uiScale)
                    font.weight: Font.DemiBold
                }
            }
        }
    }

    MouseArea {
        id: cardArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: if (card.entryPath) card.selectRequested(card.entryPath)
        onDoubleClicked: if (!card.busy && card.entryPath) card.applyRequested(card.entryPath)
    }

    Rectangle {
        id: favoriteButton
        objectName: "wallpaperFavorite:" + card.entryPath
        opacity: card.busy ? 0.6 : 1
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: card.inset * 2
        width: Math.round(34 * card.uiScale)
        height: width
        radius: width / 2
        color: card.isFavorite || favoriteArea.containsMouse ? Theme.accent : Theme.surface
        border.width: 1
        border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, .22)
        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
        scale: Theme.motionEnabled && favoriteArea.pressed ? .88 : 1
        Behavior on scale { NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic } }
        Accessible.role: Accessible.Button
        Accessible.name: card.isFavorite ? I18n.t("Убрать из избранного", "Remove favorite") : I18n.t("В избранное", "Add favorite")
        Accessible.onPressAction: if (!card.busy && card.entryPath) card.favoriteRequested(card.entryPath)
        Text {
            anchors.centerIn: parent
            text: card.isFavorite ? "♥" : "♡"
            color: Theme.readableInk(Theme.fg, favoriteButton.color)
            font.pixelSize: Math.round(17 * card.uiScale)
            font.weight: Font.DemiBold
        }
        MouseArea {
            id: favoriteArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: if (!card.busy && card.entryPath) card.favoriteRequested(card.entryPath)
            onDoubleClicked: mouse => { mouse.accepted = true }
        }
    }
}
