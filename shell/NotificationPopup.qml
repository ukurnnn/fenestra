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
    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? viewport : null; radius: Theme.popupRadius }
    }

    readonly property string edge: BarConfig.edgeOn(screen)
    readonly property int xInset: edge === "left" || edge === "right" ? BarConfig.panelThickness : 0
    readonly property int yInset: edge === "top" || edge === "bottom" ? BarConfig.panelThickness : 0
    implicitWidth: Math.min(390 * Theme.popupWidthScale, Math.max(1, (screen?.width ?? 390) - xInset - 16))
    implicitHeight: Math.min(popupColumn.implicitHeight + 16, 520 * Theme.popupWidthScale, Math.max(1, (screen?.height ?? 600) - yInset - 16))

    Timer {
        interval: 1000
        running: NotificationService.popups.length > 0
        repeat: true
        onTriggered: NotificationService.expirePopups()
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
                    width: popupColumn.width
                    radius: Theme.popupRadius
                    base: Theme.glassPanelStrong
                    edge: modelData.urgency === 2 ? Theme.red : Theme.glassEdge
                    borderWidth: 1
                    highlight: false
                    readingSurface: true
                    implicitHeight: contentLayout.implicitHeight + 20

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
                        anchors.margins: 10
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: notifCard.redacted ? I18n.t("Уведомление", "Notification") : (notifCard.modelData.appName || I18n.appFallback) + ((notifCard.modelData.count || 1) > 1 ? " • " + notifCard.modelData.count : "")
                                color: Theme.accent
                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); font.bold: true
                                elide: Text.ElideRight
                            }
                            MenuParts.PopupAction {
                                visible: !notifCard.redacted
                                text: I18n.t("Очистить", "Clear")
                                accessibleLabel: I18n.t("Очистить уведомления %1", "Clear notifications from %1").arg(notifCard.modelData.appName || I18n.appFallback)
                                hoverInk: Theme.red
                                focusPolicy: Qt.NoFocus
                                onClicked: NotificationService.dismissApp(notifCard.modelData.appName)
                            }
                            MenuParts.PopupAction {
                                text: "×"; accessibleLabel: I18n.t("Закрыть уведомление", "Dismiss notification")
                                font.pixelSize: Math.round(18 * FontConfig.scale)
                                hoverInk: Theme.red
                                focusPolicy: Qt.NoFocus
                                onClicked: NotificationService.dismiss(notifCard.notifId)
                            }
                        }

                        Text { Layout.fillWidth: true; visible: notifCard.redacted || (notifCard.modelData.summary || "") !== ""; textFormat: Text.PlainText; text: notifCard.redacted ? I18n.t("Содержимое скрыто правилом фокуса", "Content hidden by focus rule") : (notifCard.modelData.summary || ""); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale); font.bold: true; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                        Text { Layout.fillWidth: true; visible: !notifCard.redacted && (notifCard.modelData.body || "") !== ""; textFormat: Text.PlainText; text: notifCard.redacted ? "" : (notifCard.modelData.body || ""); color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight }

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
                            Layout.preferredHeight: tiles.tileRows * tiles.tileH + Math.max(0, tiles.tileRows - 1) * 10
                            visible: !notifCard.redacted && (notifCard.modelData.actions || []).length > 0

                            GridLayout {
                                id: tiles
                                anchors.top: parent.top
                                width: parent.width
                                readonly property int tileW: Math.min(width, 100 * Theme.popupWidthScale)
                                readonly property int tileH: Math.round(42 * Theme.popupWidthScale)
                                readonly property int gap: 10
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
                                        Column {
                                            anchors.centerIn: parent
                                            width: Math.max(1, parent.width - 12)
                                            spacing: 2
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: "󰄬"
                                                color: actionArea.containsMouse ? Theme.accentInk : Theme.accent
                                                font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                            Text {
                                                id: actionText
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: parent.width
                                                horizontalAlignment: Text.AlignHCenter
                                                textFormat: Text.PlainText
                                                text: actionButton.modelData.text || actionButton.modelData.identifier || I18n.actionFallback
                                                color: actionArea.containsMouse ? Theme.accentInk : Theme.fg
                                                font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale)
                                                elide: Text.ElideRight
                                            }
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
