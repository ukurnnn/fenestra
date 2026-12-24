pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."

// Right-hand inspector: selected photo, honest Matugen result, and explicit
// actions. It never writes a setting or changes the actual wallpaper itself.
Item {
    id: root
    property var wallpaper: null
    property var palette: null
    property bool loading: false
    property bool busy: false
    property bool applyAvailable: true
    signal applyRequested(string path)
    signal favoriteRequested(string path)

    readonly property real uiScale: FontConfig.scale
    readonly property bool compactHeight: height < Math.round(500 * uiScale)
    readonly property int pad: Math.round((compactHeight ? 8 : 12) * uiScale)
    // Keep every palette swatch and the primary action in view on a short
    // inspector. Optional explanatory lines yield first, then the image.
    readonly property real chromeHeight: previewHeading.height + nameHeading.height
        + paletteHeading.height + swatchPanel.height
        + (filenameCaption.visible ? filenameCaption.height : 0)
        + (endCaption.visible ? endCaption.height : 0)
        + body.spacing * (4 + Number(filenameCaption.visible) + Number(endCaption.visible))
    readonly property bool hasWallpaper: !!wallpaper && !!wallpaper.path
    readonly property bool current: hasWallpaper && wallpaper.current === true
    readonly property bool favorite: hasWallpaper && wallpaper.favorite === true
    readonly property bool validPalette: hasWallpaper && !loading && !!palette
        && ["bg", "surface", "fg", "accent", "accent2"].every(key => /^#[0-9a-f]{6}$/i.test(String(palette[key] || "")))
    readonly property bool canApply: hasWallpaper && applyAvailable && !busy && !current
    implicitWidth: Math.round(355 * uiScale)
    implicitHeight: Math.round(500 * uiScale)

    Rectangle {
        anchors.fill: parent
        radius: Theme.tileRadius
        color: Theme.surface
        border.width: 1
        border.color: Theme.glassEnabled ? Theme.glassEdge : Theme.overlay
    }

    component Caption: Text {
        color: Theme.readableInk(Theme.fgMuted, Theme.surface)
        font.family: FontConfig.family
        font.pixelSize: Math.round(10 * root.uiScale)
        textFormat: Text.PlainText
        maximumLineCount: 1
        elide: Text.ElideRight
    }
    component Heading: Text {
        color: Theme.readableInk(Theme.fg, Theme.surface)
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * root.uiScale)
        font.weight: Font.DemiBold
        textFormat: Text.PlainText
        maximumLineCount: 1
        elide: Text.ElideRight
    }

    Flickable {
        id: scroll
        anchors.fill: parent
        anchors.margins: root.pad
        anchors.bottomMargin: root.pad + footer.height + root.pad
        contentWidth: width
        contentHeight: body.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        onHeightChanged: returnToBounds()
        onContentHeightChanged: returnToBounds()

        Column {
            id: body
            width: scroll.width
            spacing: Math.round((root.compactHeight ? 6 : 10) * root.uiScale)

            RowLayout {
                id: previewHeading
                width: parent.width
                spacing: 6
                Heading {
                    Layout.fillWidth: true
                    text: I18n.t("Предпросмотр", "Preview")
                }
                Caption {
                    text: I18n.t("НЕ ПРИМЕНЕНО", "NOT APPLIED")
                    visible: root.hasWallpaper && !root.current
                    font.pixelSize: Math.round(9 * root.uiScale)
                }
                Rectangle {
                    visible: root.current
                    Layout.preferredHeight: activeText.implicitHeight + 8
                    Layout.preferredWidth: activeText.implicitWidth + 12
                    radius: height / 2
                    color: Theme.primaryContainer
                    Text {
                        id: activeText
                        anchors.centerIn: parent
                        color: Theme.readableInk(Theme.containerInk, parent.color)
                        text: I18n.t("ТЕКУЩИЕ", "CURRENT")
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(9 * root.uiScale)
                        font.weight: Font.DemiBold
                    }
                }
            }

            // Matte photo mount; the dark inset isolates image content from
            // shell text contrast and keeps the preview truthful in Glass.
            Rectangle {
                id: mount
                width: parent.width
                readonly property real idealHeight: Math.max(Math.round(128 * root.uiScale),
                    Math.min(Math.round(260 * root.uiScale), Math.round(width * 9 / 16))) + 10
                height: root.compactHeight
                    ? Math.max(Math.round(75 * root.uiScale), Math.min(idealHeight, scroll.height - root.chromeHeight))
                    : idealHeight
                radius: Math.min(Theme.tileRadius, 13)
                color: Theme.bg
                border.width: 1
                border.color: Theme.overlay
                Item {
                    id: viewport
                    anchors.fill: parent
                    anchors.margins: 5
                    clip: true
                    WallpaperPreviewPhoto {
                        id: photo
                        objectName: "wallpaperPreviewPhoto"
                        anchors.fill: parent
                        uri: root.hasWallpaper ? String(root.wallpaper.uri || "") : ""
                    }
                    // Miniature desktop chrome is optional and appears only
                    // with a real, valid palette for the selected image.
                    Loader {
                        anchors.fill: parent
                        active: root.validPalette && photo.ready && viewport.width >= 160 && viewport.height >= 100
                        sourceComponent: WallpaperPreviewDesktop { palette: root.palette }
                        opacity: active ? 1 : 0
                        Behavior on opacity { enabled: Theme.motionEnabled; NumberAnimation { duration: Theme.motionEnter } }
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: !photo.ready
                        color: root.hasWallpaper ? Qt.rgba(0.08, 0.09, 0.10, 0.72) : Theme.bg
                        Column {
                            width: parent.width - 20
                            anchors.centerIn: parent
                            spacing: 7
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.hasWallpaper ? (photo.failed ? "×" : "···") : "▧"
                                color: root.hasWallpaper ? "#ffffff" : Theme.readableInk(Theme.fgMuted, Theme.bg)
                                font.family: FontConfig.family
                                font.pixelSize: Math.round(25 * root.uiScale)
                            }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                text: !root.hasWallpaper ? I18n.t("Выберите обои из галереи", "Select a wallpaper from the gallery")
                                    : photo.failed ? I18n.t("Не удалось открыть изображение", "Could not load image")
                                    : I18n.t("Загрузка изображения…", "Loading image…")
                                font.family: FontConfig.family
                                font.pixelSize: Math.round(11 * root.uiScale)
                                color: root.hasWallpaper ? "#e5e7eb" : Theme.readableInk(Theme.fgMuted, Theme.bg)
                            }
                        }
                    }
                }
            }

            Heading {
                id: nameHeading
                width: parent.width
                font.pixelSize: Math.round(15 * root.uiScale)
                text: root.hasWallpaper ? String(root.wallpaper.name || root.wallpaper.path.split("/").pop()) : I18n.t("Обои не выбраны", "No wallpaper selected")
            }
            Caption {
                id: filenameCaption
                width: parent.width
                text: root.hasWallpaper ? (root.wallpaper.path.split("/").pop() || "") : I18n.t("Демонстрация не меняет рабочий стол", "Preview does not change your desktop")
                visible: !root.compactHeight && (!root.hasWallpaper || text !== root.wallpaper.name)
            }
            RowLayout {
                id: paletteHeading
                width: parent.width
                Heading {
                    Layout.fillWidth: true
                    text: I18n.t("Палитра Matugen", "Matugen palette")
                }
                Caption {
                    text: root.validPalette ? I18n.t("ПРОБА", "SAMPLE") : ""
                }
            }

            Rectangle {
                id: swatchPanel
                width: parent.width
                readonly property int columns: width >= Math.round((root.compactHeight ? 210 : 350) * root.uiScale) ? 5
                    : width >= Math.round(150 * root.uiScale) ? 3 : 2
                readonly property int swatchHeight: Math.round((root.compactHeight ? 40 : 47) * root.uiScale)
                height: root.validPalette ? 10 + Math.ceil(5 / columns) * swatchHeight
                    + (Math.ceil(5 / columns) - 1) * 3 : Math.round(52 * root.uiScale)
                radius: Math.min(Theme.tileRadius, 10)
                color: Theme.bg
                border.width: 1
                border.color: Theme.overlay
                Grid {
                    anchors.fill: parent
                    anchors.margins: 5
                    columns: swatchPanel.columns
                    spacing: 3
                    visible: root.validPalette
                    Repeater {
                        model: root.validPalette ? [
                            { value: root.palette.bg, title: I18n.t("Фон", "Background"), short: I18n.t("Фон", "Bg") },
                            { value: root.palette.surface, title: I18n.t("Слой", "Surface"), short: I18n.t("Слой", "Layer") },
                            { value: root.palette.fg, title: I18n.t("Текст", "Text"), short: I18n.t("Текст", "Text") },
                            { value: root.palette.accent, title: I18n.t("Акцент", "Accent"), short: I18n.t("Акц.", "Accent") },
                            { value: root.palette.accent2, title: I18n.t("Доп.", "Secondary"), short: I18n.t("Доп.", "Alt") }
                        ] : []
                        delegate: Rectangle {
                            id: swatch
                            required property var modelData
                            width: (parent.width - parent.spacing * (swatchPanel.columns - 1)) / swatchPanel.columns
                            height: swatchPanel.swatchHeight
                            radius: 6
                            color: modelData.value
                            border.width: 1
                            border.color: Theme.readableInk(Theme.fg, color)
                            Accessible.role: Accessible.Graphic
                            Accessible.name: modelData.title + ": " + modelData.value
                            Column {
                                anchors.centerIn: parent
                                width: parent.width - 5
                                spacing: 2
                                Text {
                                    width: parent.width
                                    text: root.compactHeight ? swatch.modelData.short : swatch.modelData.title
                                    color: Theme.readableInk(Theme.fg, swatch.color)
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round(9 * root.uiScale)
                                    font.weight: Font.Medium
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: parent.width
                                    visible: swatch.width >= Math.round(48 * root.uiScale)
                                    text: String(swatch.modelData.value).toUpperCase()
                                    color: Theme.readableInk(Theme.fg, swatch.color)
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round(8 * root.uiScale)
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
                Text {
                    anchors.fill: parent
                    anchors.margins: 7
                    visible: !root.validPalette
                    text: root.loading ? I18n.t("Создание палитры…", "Extracting palette…")
                        : root.hasWallpaper ? I18n.t("Палитра недоступна", "Palette unavailable")
                        : I18n.t("Цвета появятся после выбора", "Colors appear after selection")
                    color: Theme.readableInk(Theme.fgMuted, Theme.bg)
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(10 * root.uiScale)
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.WordWrap
                }
            }
            Caption {
                id: endCaption
                width: parent.width
                visible: !root.compactHeight
                text: root.validPalette ? I18n.t("Образец · цвета ещё не сохранены", "Specimen · colors not saved yet")
                    : I18n.t("Обои меняются только по кнопке ниже", "Wallpaper changes only with the button below")
            }
        }
    }

    // Very small windows may still need scrolling. Show a subtle passive
    // thumb rather than leaving the overflow undiscoverable.
    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 2
        y: scroll.y + (scroll.contentHeight > 0 ? scroll.contentY / scroll.contentHeight * scroll.height : 0)
        height: scroll.contentHeight > 0 ? Math.max(12, scroll.height * scroll.height / scroll.contentHeight) : 0
        width: 3
        radius: 2
        color: Theme.overlay
        visible: scroll.contentHeight > scroll.height + 1
    }

    RowLayout {
        id: footer
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.margins: root.pad
        height: Math.round((root.compactHeight ? 38 : 43) * root.uiScale)
        spacing: 7

        Rectangle {
            id: favoriteAction
            objectName: "wallpaperPreviewFavorite"
            Layout.preferredWidth: footer.height
            Layout.fillHeight: true
            radius: Theme.materialActive ? height / 2 : Theme.tileRadius
            color: root.favorite ? Theme.primaryContainer : favoriteMouse.containsMouse ? Theme.surface1 : Theme.bg
            border.width: activeFocus ? Theme.focusWidth : 1
            border.color: activeFocus ? Theme.accent : Theme.overlay
            enabled: root.hasWallpaper && !root.busy
            opacity: enabled ? 1 : Theme.disabledOpacity
            activeFocusOnTab: enabled
            Accessible.role: Accessible.Button
            Accessible.name: root.favorite ? I18n.t("Убрать из избранного", "Remove from favorites") : I18n.t("В избранное", "Add to favorites")
            Accessible.onPressAction: if (enabled) root.favoriteRequested(root.wallpaper.path)
            Keys.onSpacePressed: if (enabled) root.favoriteRequested(root.wallpaper.path)
            Keys.onReturnPressed: if (enabled) root.favoriteRequested(root.wallpaper.path)
            Text {
                anchors.centerIn: parent
                text: root.favorite ? "♥" : "♡"
                color: Theme.readableInk(root.favorite ? Theme.containerInk : Theme.fg, parent.color)
                font.family: FontConfig.family
                font.pixelSize: Math.round(20 * root.uiScale)
                scale: favoriteMouse.containsPress ? 0.86 : 1
                Behavior on scale { enabled: Theme.motionEnabled; NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic } }
            }
            Behavior on color { enabled: Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }
            MouseArea {
                id: favoriteMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.favoriteRequested(root.wallpaper.path)
            }
        }

        Rectangle {
            id: applyAction
            objectName: "wallpaperPreviewApply"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.fillHeight: true
            radius: Theme.materialActive ? height / 2 : Theme.tileRadius
            color: root.current || !root.hasWallpaper ? Theme.bg : (applyMouse.containsMouse ? Theme.accent2 : Theme.accent)
            border.width: activeFocus ? Theme.focusWidth : 0
            border.color: Theme.readableInk(Theme.fg, color)
            enabled: root.canApply
            opacity: enabled || root.current ? 1 : Theme.disabledOpacity
            activeFocusOnTab: enabled
            Accessible.role: Accessible.Button
            Accessible.name: root.busy ? I18n.t("Применение обоев", "Applying wallpaper") : root.current ? I18n.t("Текущие обои", "Current wallpaper") : I18n.t("Применить обои", "Apply wallpaper")
            Accessible.onPressAction: if (enabled) root.applyRequested(root.wallpaper.path)
            Keys.onSpacePressed: if (enabled) root.applyRequested(root.wallpaper.path)
            Keys.onReturnPressed: if (enabled) root.applyRequested(root.wallpaper.path)
            Text {
                anchors.centerIn: parent
                width: parent.width - 12
                text: root.busy ? I18n.t("Применение…", "Applying…")
                    : root.current ? I18n.t("✓ Установлено", "✓ Applied")
                    : I18n.t("Применить →", "Apply →")
                color: Theme.readableInk(Theme.fg, parent.color)
                textFormat: Text.PlainText
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                font.family: FontConfig.family
                font.pixelSize: Math.round(12 * root.uiScale)
                font.weight: Font.DemiBold
                scale: applyMouse.containsPress ? 0.94 : 1
                Behavior on scale { enabled: Theme.motionEnabled; NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic } }
            }
            Behavior on color { enabled: Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }
            MouseArea {
                id: applyMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.applyRequested(root.wallpaper.path)
            }
        }
    }
}
