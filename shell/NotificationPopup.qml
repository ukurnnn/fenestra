pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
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

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? popupColumn : null; radius: 12 }
    }

    implicitWidth: 390
    implicitHeight: Math.min(popupColumn.implicitHeight + 16, 520)

    Timer {
        interval: 1000
        running: NotificationService.popups.length > 0
        repeat: true
        onTriggered: NotificationService.expirePopups()
    }

    Column {
        id: popupColumn
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 8
        anchors.rightMargin: 8
        spacing: 8
        width: 374

        Repeater {
            model: NotificationService.popups.slice(0, 5)
            delegate: GlassSurface {
                id: notifCard
                required property var modelData
                property int notifId: modelData.id
                readonly property bool redacted: NotificationService.privateBanners
                width: 374
                radius: 12
                base: Theme.glassPanelStrong
                edge: modelData.urgency === 2 ? Theme.red : Theme.glassEdge
                borderWidth: 1
                highlight: false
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
                        Text {
                            visible: !notifCard.redacted
                            text: I18n.t("Очистить", "Clear")
                            color: clearAppArea.containsMouse ? Theme.red : Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale)
                            MouseArea { id: clearAppArea; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NotificationService.dismissApp(notifCard.modelData.appName) }
                        }
                        Text {
                            text: "󰅖"
                            color: closeArea.containsMouse ? Theme.red : Theme.overlay
                            font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                            MouseArea { id: closeArea; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NotificationService.dismiss(notifCard.notifId) }
                        }
                    }

                    Text { Layout.fillWidth: true; visible: notifCard.redacted || (notifCard.modelData.summary || "") !== ""; textFormat: Text.PlainText; text: notifCard.redacted ? I18n.t("Содержимое скрыто правилом фокуса", "Content hidden by focus rule") : (notifCard.modelData.summary || ""); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale); font.bold: true; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                    Text { Layout.fillWidth: true; visible: !notifCard.redacted && (notifCard.modelData.body || "") !== ""; textFormat: Text.PlainText; text: notifCard.redacted ? "" : (notifCard.modelData.body || ""); color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 140
                        visible: !notifCard.redacted && notifCard.modelData.preview === true && (notifCard.modelData.image || "") !== ""
                        radius: 8
                        color: Theme.chipFill
                        clip: true

                        Image {
                            id: previewImage
                            anchors.fill: parent
                            source: {
                                if (notifCard.redacted || !notifCard.modelData.preview) return ""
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
                            readonly property int tileW: 100
                            readonly property int tileH: 42
                            readonly property int gap: 10
                            readonly property int cols: Math.max(1, Math.min(rep.count, Math.floor((width + gap) / (tileW + gap))))
                            readonly property int tileRows: Math.ceil(rep.count / cols)
                            columns: cols
                            columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                            rowSpacing: gap

                            Repeater {
                                id: rep
                                model: notifCard.redacted ? [] : (notifCard.modelData.actions || [])
                                delegate: Rectangle {
                                    id: actionButton
                                    required property var modelData
                                    width: 100; height: 42; radius: 14
                                    color: Theme.emphasis(false, false, actionArea.containsMouse)
                                    border.color: Theme.glassBorder; border.width: 1
                                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 2
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: "󰄬"
                                            color: actionArea.containsMouse ? Theme.accentInk : Theme.accent
                                            font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                        Text {
                                            id: actionText
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 88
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
