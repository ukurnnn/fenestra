pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import "menuparts" as MenuParts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: root
    anchors { top: true; right: true }
    color: "transparent"
    visible: NotificationService.popups.length > 0
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-notifications"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Blank outside margins are not controls, and a passive banner must not
    // intercept clicks meant for the application below them.
    mask: Region { item: viewport }
    // A scrollable stack is one optical sheet, not five refracting planes.
    // Native geometry fits it exactly and never spills beyond the viewport.
    NativePanelBackdrop {
        id: nativeBackdrop
        host: root
        target: stackSheet
        cornerRadius: stackSheet.radius
    }
    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur && !nativeBackdrop.layerRequested ? stackSheet : null; radius: stackSheet.radius }
    }

    readonly property string edge: MonitorLayouts.edge(screen, "bar")
    readonly property int xInset: edge === "left" || edge === "right" ? MonitorLayouts.inset(screen) : 0
    readonly property int yInset: edge === "top" || edge === "bottom" ? MonitorLayouts.inset(screen) : 0
    implicitWidth: Math.min(386 * Theme.popupWidthScale, Math.max(1, (screen?.width ?? 390) - xInset - 16))
    implicitHeight: Math.min(popupColumn.implicitHeight + 16, 520 * Theme.popupWidthScale, Math.max(1, (screen?.height ?? 600) - yInset - 16))

    Timer {
        interval: 1000
        running: NotificationService.popups.length > 0
        repeat: true
        onTriggered: NotificationService.expirePopups()
    }

    GlassSurface {
        id: stackSheet
        anchors.fill: parent
        anchors.margins: 4
        visible: Theme.glassEnabled
        enabled: false
        radius: Theme.popupRadius
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        materialKind: "panel"
        readingSurface: true
        compositorGlass: nativeBackdrop.engaged
        animateColor: true
    }

    Flickable {
        id: viewport
        anchors.fill: parent
        anchors.margins: 8
        clip: true
        contentWidth: width
        contentHeight: popupColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        onContentHeightChanged: returnToBounds()
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        Column {
            id: popupColumn
            spacing: 8
            width: viewport.width

            Repeater {
                model: NotificationService.popups.slice(0, 5)
                delegate: GlassSurface {
                    id: notifCard
                    required property var modelData
                    property int notifId: modelData.id
                    readonly property bool redacted: NotificationService.privateBanners
                    readonly property bool urgent: !redacted && modelData.urgency === 2
                    readonly property string sourceLabel: redacted ? I18n.t("Приватное уведомление", "Private notification")
                        : modelData.appName || I18n.appFallback
                    readonly property string timeLabel: {
                        if (redacted || !modelData.timestamp) return ""
                        const value = new Date(modelData.timestamp)
                        return isNaN(value.getTime()) ? "" : Qt.formatTime(value, "HH:mm")
                    }
                    width: popupColumn.width
                    radius: Theme.glassEnabled ? Theme.tileRadius : Theme.popupRadius
                    base: Theme.glassEnabled ? Theme.glassCard : Theme.glassPanelStrong
                    edge: urgent ? Theme.red : Theme.glassEdge
                    borderWidth: 1
                    highlight: false
                    materialKind: "nested"
                    readingSurface: false
                    implicitHeight: contentLayout.implicitHeight + 2 * contentLayout.inset

                    // A newly received card fades and travels inward from the
                    // notification edge. Dismissed/expired cards are removed
                    // immediately: do not keep private notification data alive
                    // in a second model just to animate an exit.
                    property bool arrived: false
                    PopupReveal { id: cardReveal; shown: notifCard.arrived }
                    Component.onCompleted: Qt.callLater(() => { if (notifCard) notifCard.arrived = true })
                    opacity: cardReveal.progress
                    transform: Translate {
                        x: (1 - cardReveal.spatialProgress) * Theme.motionIntensity * (Theme.materialActive ? 18 : 10)
                    }


                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                        onEntered: notifCard.modelData.expiresAt = Date.now() + 60000
                        onExited: notifCard.modelData.expiresAt = Date.now() + NotificationService.timeoutFor(notifCard.modelData.urgency)
                    }

                    ColumnLayout {
                        id: contentLayout
                        anchors.fill: parent
                        readonly property int inset: Math.round(13 * Theme.popupWidthScale)
                        anchors.margins: inset
                        spacing: 5

                        RowLayout {
                            Layout.fillWidth: true; spacing: 7
                            Rectangle {
                                implicitWidth: Math.round(27 * Theme.popupWidthScale); implicitHeight: implicitWidth
                                radius: Math.round(width / 3)
                                color: Qt.rgba(mark.color.r, mark.color.g, mark.color.b, .15)
                                Text {
                                    id: mark; anchors.centerIn: parent
                                    text: notifCard.redacted ? "󰌾" : notifCard.urgent ? "!" : "󰂚"
                                    color: notifCard.urgent ? Theme.red : Theme.accent
                                    font.family: FontConfig.family; font.pixelSize: Math.round(14 * FontConfig.scale)
                                    font.weight: Font.DemiBold
                                }
                            }
                            Text {
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                textFormat: Text.PlainText
                                text: notifCard.sourceLabel
                                color: Theme.glassPanelInk
                                font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            Text {
                                visible: !!notifCard.timeLabel; text: notifCard.timeLabel
                                color: Theme.glassPanelMutedInk; font.family: FontConfig.family
                                font.pixelSize: Math.round(10 * FontConfig.scale)
                            }
                            MenuParts.PopupAction {
                                visible: !notifCard.redacted
                                text: "󰃢"
                                accessibleLabel: I18n.t("Очистить уведомления %1", "Clear notifications from %1").arg(notifCard.sourceLabel)
                                ToolTip.visible: hovered; ToolTip.text: accessibleLabel
                                font.pixelSize: Math.round(14 * FontConfig.scale)
                                hoverInk: Theme.red; focusPolicy: Qt.NoFocus
                                onClicked: NotificationService.dismissApp(notifCard.modelData.appName)
                            }
                            MenuParts.PopupAction {
                                text: "×"; accessibleLabel: I18n.t("Закрыть уведомление", "Dismiss notification")
                                ToolTip.visible: hovered; ToolTip.text: accessibleLabel
                                font.pixelSize: Math.round(18 * FontConfig.scale)
                                hoverInk: Theme.red; focusPolicy: Qt.NoFocus
                                onClicked: NotificationService.dismiss(notifCard.notifId)
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: notifCard.redacted || !!notifCard.modelData.summary
                            textFormat: Text.PlainText
                            text: notifCard.redacted ? I18n.t("Содержимое скрыто", "Content hidden") : notifCard.modelData.summary || ""
                            color: Theme.glassPanelInk; font.family: FontConfig.family
                            font.pixelSize: Math.round(16 * FontConfig.scale); font.weight: Font.DemiBold
                            wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: notifCard.redacted || !!notifCard.modelData.body
                            textFormat: Text.PlainText
                            text: notifCard.redacted ? I18n.t("Действует правило фокуса.", "A focus rule is active.") : notifCard.modelData.body || ""
                            color: Theme.glassPanelMutedInk; font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale)
                            wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: !notifCard.redacted && (notifCard.urgent || (notifCard.modelData.count || 1) > 1)
                            text: {
                                if (notifCard.redacted) return ""
                                const info = []
                                if (notifCard.urgent) info.push(NotificationService.dnd && NotificationService.allowUrgent
                                    ? I18n.t("Срочное · пропущено в режиме «Не беспокоить»", "Urgent · allowed during Do Not Disturb")
                                    : I18n.t("Срочное", "Urgent"))
                                if ((notifCard.modelData.count || 1) > 1)
                                    info.push(I18n.t("Получено: %1", "Received: %1").arg(notifCard.modelData.count))
                                return info.join("  ·  ")
                            }
                            color: notifCard.urgent ? Theme.red : Theme.accent; font.family: FontConfig.family
                            font.pixelSize: Math.round(10 * FontConfig.scale)
                            wrapMode: Text.Wrap
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 140
                            // Do not reserve a blank image well for broken or redacted previews.
                            visible: !notifCard.redacted && previewImage.status === Image.Ready
                            radius: 8
                            color: Theme.chipFill
                            clip: true

                            Image {
                                id: previewImage
                                anchors.fill: parent
                                source: {
                                    if (notifCard.redacted || notifCard.modelData.preview !== true) return ""
                                    var p = notifCard.modelData.image || ""
                                    if (p === "") return ""
                                    if (p.indexOf("://") !== -1) return p
                                    return encodeURI("file://" + p)
                                }
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: tiles.tileRows * tiles.tileH + Math.max(0, tiles.tileRows - 1) * tiles.gap
                            visible: !notifCard.redacted && (notifCard.modelData.actions || []).length > 0

                            GridLayout {
                                id: tiles
                                anchors.top: parent.top
                                width: parent.width
                                readonly property int tileW: Math.min(width, 100 * Theme.popupWidthScale)
                                readonly property int tileH: Math.round(33 * Theme.popupWidthScale)
                                readonly property int gap: 6
                                readonly property int cols: Math.max(1, Math.min(rep.count, Math.floor((width + gap) / (tileW + gap))))
                                readonly property int tileRows: Math.ceil(rep.count / cols)
                                columns: cols
                                columnSpacing: gap
                                rowSpacing: gap

                                Repeater {
                                    id: rep
                                    model: notifCard.redacted ? [] : (notifCard.modelData.actions || [])
                                    delegate: Rectangle {
                                        id: actionButton
                                        required property var modelData
                                        Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.preferredHeight: tiles.tileH; radius: Theme.tileRadius
                                        Accessible.role: Accessible.Button
                                        Accessible.name: actionText.text
                                        Accessible.onPressAction: NotificationService.invokeAction(notifCard.notifId, modelData.identifier)
                                        color: Theme.emphasis(false, false, actionArea.containsMouse)
                                        border.color: Theme.glassBorder; border.width: 1
                                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                        Text {
                                            id: actionText
                                            anchors.fill: parent; anchors.margins: 5
                                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                            textFormat: Text.PlainText
                                            text: actionButton.modelData.text || actionButton.modelData.identifier || I18n.actionFallback
                                            color: actionArea.containsMouse ? Theme.accentInk : Theme.fg
                                            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }
                                        MouseArea {
                                            id: actionArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: NotificationService.invokeAction(notifCard.notifId, actionButton.modelData.identifier)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
