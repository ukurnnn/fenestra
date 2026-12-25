pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "menuparts" as MenuParts

PopupPanel {
    id: root
    interactionItem: menuBox
    interactionRadius: menuBox.effectiveRadius
    WlrLayershell.namespace: "quickshell-thememenu"
    property string paletteName: ""

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur && !root.nativeBackdropRequested && root.revealProgress > 0 ? menuBox : null; radius: menuBox.radius }
    }
    IpcHandler { target: "thememenu"; function toggle(): void { root.togglePanel() } }
    onVisibleChanged: if (visible && !closing) menuBox.openPicker()
    onClosingChanged: if (visible && !closing) Qt.callLater(menuBox.openPicker)

    GlassSurface {
        id: menuBox
        anchors.centerIn: parent
        width: Math.max(1, Math.min(root.width - 24, 448 * Theme.popupWidthScale))
        height: Math.max(1, Math.min(body.implicitHeight + 2 * Theme.popupInset, root.height - 24))
        opacity: root.nativeBackdropActive ? 1 : root.revealProgress; contentOpacity: root.nativeBackdropActive ? root.revealProgress : 1; scale: root.popupScale
        transform: Translate { y: root.popupTravel * 0.5 }
        radius: Theme.popupRadius; readingSurface: true; materialKind: "panel"; compositorGlass: root.nativeBackdropActive; highlight: true
        base: Theme.glassPanelStrong; edge: Theme.glassBorderStrong
        focus: true
        readonly property var choices: [
            {key: "glass", title: I18n.t("Стекло", "Glass"), hint: I18n.t("Прозрачные панели и мягкие блики", "Translucent panels and soft highlights")},
            {key: "material", title: "Material UI", hint: I18n.t("Тональные поверхности и округлые формы", "Tonal surfaces and rounded shapes")},
            {key: "classic", title: I18n.t("Классика", "Classic"), hint: I18n.t("Чёткие границы и плоские панели", "Defined edges and flat panels")}
        ]
        property int focusIndex: 0
        function revealChoice() {
            const row = choicesRep.itemAt(focusIndex)
            if (!row) return
            const y = row.mapToItem(body, 0, 0).y
            scroll.contentY = Math.max(0, Math.min(scroll.contentHeight - scroll.height,
                Math.min(y, Math.max(scroll.contentY, y + row.height - scroll.height))))
        }
        function openPicker() {
            const effective = choices.findIndex(c => c.key === Theme.renderStyle)
            focusIndex = effective >= 0 ? effective : Math.max(0, choices.findIndex(c => c.key === Theme.uiStyle))
            forceActiveFocus(Qt.PopupFocusReason)
            Qt.callLater(revealChoice)
        }
        function choose(index) {
            if (!root.visible || root.closing || !choices[index]) return
            // Re-accepting the checked radio is a no-op, not a manual override
            // that cancels the scenario and persists its temporary material.
            if (choices[index].key !== Theme.renderStyle) Theme.setUiStyle(choices[index].key)
            root.dismiss()
        }
        onFocusIndexChanged: Qt.callLater(revealChoice)
        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Backtab: case Qt.Key_Left: case Qt.Key_Up: case Qt.Key_H:
                focusIndex = (focusIndex + choices.length - 1) % choices.length; break
            case Qt.Key_Tab: case Qt.Key_Right: case Qt.Key_Down: case Qt.Key_L:
                focusIndex = (focusIndex + 1) % choices.length; break
            case Qt.Key_Home: focusIndex = 0; break
            case Qt.Key_End: focusIndex = choices.length - 1; break
            case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space:
                if (!event.isAutoRepeat) choose(focusIndex); break
            case Qt.Key_Escape: root.dismiss(); break
            default: return
            }
            event.accepted = true
        }
        MouseArea { anchors.fill: parent }
        Flickable {
            id: scroll
            anchors.fill: parent; anchors.margins: Theme.popupInset
            clip: true; contentWidth: width; contentHeight: body.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            Controls.ScrollBar.vertical: Controls.ScrollBar { policy: Controls.ScrollBar.AsNeeded }
            ColumnLayout {
                id: body
                width: scroll.width; spacing: 7
                RowLayout {
                    Layout.fillWidth: true; Layout.bottomMargin: 3
                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("Оформление", "Appearance"); color: Theme.glassPanelInk; font.family: FontConfig.family
                        font.pixelSize: Math.round(21 * FontConfig.scale); font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                    }
                    MenuParts.PopupAction {
                        text: "×"; accessibleLabel: I18n.t("Закрыть", "Close")
                        font.pixelSize: Math.round(19 * FontConfig.scale)
                        hoverInk: Theme.red; onClicked: root.dismiss()
                    }
                }
                Rectangle {
                    id: paletteCard
                    Layout.fillWidth: true; Layout.bottomMargin: 5
                    implicitHeight: paletteText.implicitHeight + 22
                    radius: Theme.tileRadius
                    color: Qt.tint(Theme.bg, Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, .12))
                    RowLayout {
                        id: paletteText
                        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 13; anchors.rightMargin: 13; spacing: 10
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 3
                            Text {
                                Layout.fillWidth: true
                                text: I18n.t("Текущая палитра", "Current palette")
                                color: Theme.readableInk(Theme.fgMuted, paletteCard.color)
                                font.family: FontConfig.family; font.pixelSize: Math.round(10 * FontConfig.scale)
                            }
                            Text {
                                id: paletteLabel
                                Layout.fillWidth: true; wrapMode: Text.Wrap
                                property string mode: Theme.materialLight ? I18n.light : I18n.dark
                                text: root.paletteName ? root.paletteName + " · " + mode : mode
                                color: Theme.readableInk(Theme.fg, paletteCard.color)
                                font.family: FontConfig.family; font.pixelSize: Math.round(15 * FontConfig.scale); font.weight: Font.DemiBold
                            }
                        }
                        Row {
                            spacing: 2
                            Accessible.role: Accessible.StaticText
                            Accessible.name: I18n.t("Цвет акцента: ", "Accent color: ") + Theme.paletteAccent.toString()
                            Repeater {
                                model: [Theme.paletteAccent, Theme.accent2, Theme.fgMuted]
                                Rectangle {
                                    required property int index
                                    required property var modelData
                                    width: Math.round((index === 0 ? 24 : 12) * Theme.popupWidthScale)
                                    height: Math.round(23 * Theme.popupWidthScale); radius: 4
                                    color: modelData; Accessible.ignored: true
                                    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, .18); border.width: 1
                                }
                            }
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Стиль интерфейса", "Interface style")
                    color: Theme.glassPanelInk; font.family: FontConfig.family; font.weight: Font.DemiBold
                    font.pixelSize: Math.round(13 * FontConfig.scale)
                }
                Repeater {
                    id: choicesRep
                    model: menuBox.choices
                    Rectangle {
                        id: styleRow
                        required property int index
                        required property var modelData
                        readonly property bool current: Theme.renderStyle === modelData.key
                        readonly property bool focused: menuBox.activeFocus && menuBox.focusIndex === index
                        Layout.fillWidth: true
                        implicitHeight: Math.max(Math.round(54 * Theme.popupWidthScale), rowBody.implicitHeight + 12)
                        radius: Theme.tileRadius
                        color: current ? Qt.tint(Theme.bg, Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, .19))
                                       : choiceMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                        border.width: focused ? Theme.focusWidth : 0
                        border.color: Theme.controlFocusInk(color, Theme.fg)
                        Accessible.role: Accessible.RadioButton; Accessible.checkable: true; Accessible.checked: current
                        Accessible.name: modelData.title; Accessible.description: modelData.hint; Accessible.focused: focused
                        Accessible.onPressAction: menuBox.choose(index)
                        RowLayout {
                            id: rowBody
                            x: 9; width: parent.width - 18; anchors.verticalCenter: parent.verticalCenter
                            spacing: 11
                            MenuParts.SurfaceSample {
                                kind: styleRow.modelData.key; Layout.preferredWidth: Math.round(60 * Theme.popupWidthScale)
                                Layout.preferredHeight: Math.round(40 * Theme.popupWidthScale)
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 3
                                Text {
                                    Layout.fillWidth: true; wrapMode: Text.Wrap; text: styleRow.modelData.title
                                    color: styleRow.current ? Theme.readableInk(Theme.fg, styleRow.color) : Theme.tileInk(false, choiceMouse.containsMouse, false, styleRow.color)
                                    font.family: FontConfig.family; font.pixelSize: Math.round(14 * FontConfig.scale); font.weight: Font.DemiBold
                                }
                                Text {
                                    Layout.fillWidth: true; wrapMode: Text.Wrap; text: styleRow.modelData.hint
                                    color: styleRow.current ? Theme.readableInk(Theme.fgMuted, styleRow.color) : Theme.tileInk(false, choiceMouse.containsMouse, true, styleRow.color)
                                    font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                                }
                            }
                            Rectangle {
                                Layout.preferredWidth: 15; Layout.preferredHeight: 15; radius: 8; color: "transparent"
                                border.width: styleRow.current ? 2 : 1
                                border.color: styleRow.current ? Theme.readableInk(Theme.accent, styleRow.color) : Theme.fgMuted
                                Rectangle { anchors.centerIn: parent; visible: styleRow.current; width: 7; height: 7; radius: 4; color: parent.border.color }
                            }
                        }
                        MouseArea {
                            id: choiceMouse
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: menuBox.choose(styleRow.index)
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true; Layout.topMargin: 2; wrapMode: Text.Wrap
                    text: AutomationService.style ? I18n.t("Текущий стиль задан сценарием.", "A scenario sets the current style.")
                                                  : I18n.t("Смена стиля не меняет цветовую палитру.", "Changing style keeps your current palette.")
                    color: Theme.glassPanelMutedInk; font.family: FontConfig.family; font.pixelSize: Math.round(10 * FontConfig.scale)
                }
            }
        }
    }
}
