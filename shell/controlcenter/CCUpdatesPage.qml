pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageUpdates
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageUpdates
        groups: [[checkBtn, upgradeBtn], packagesRep]
    }
    anchors.fill: parent
    clip: true
    contentWidth: width
    contentHeight: updCol.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    function plural(n) {
        if (I18n.english) return n === 1 ? "update" : "updates"
        var m10 = n % 10, m100 = n % 100
        if (m10 === 1 && m100 !== 11) return I18n.t("обновление", "update")
        if (m10 >= 2 && m10 <= 4 && (m100 < 10 || m100 >= 20)) return I18n.t("обновления", "updates")
        return I18n.t("обновлений", "updates")
    }

    function checkTime(t) {
        if (!t || t <= 0) return I18n.t("ещё не проверялось", "not checked yet")
        return I18n.t("проверено ", "checked ") + Qt.formatDateTime(new Date(t * 1000), I18n.t("dd.MM в HH:mm", "dd.MM HH:mm"))
    }

    Column {
        id: updCol
        width: parent.width
        spacing: 12
        bottomPadding: 16

        Text {
            text: I18n.t("Обновления системы", "System updates")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((14) * FontConfig.scale)
            font.bold: true
        }

        Rectangle {
            width: parent.width
            radius: 12
            color: Theme.glassEnabled ? Theme.chipFill : Theme.bg
            border.color: Theme.chipFillHover
            border.width: 1
            implicitHeight: statusRow.implicitHeight + 24

            Row {
                id: statusRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 12

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰚰"
                    color: UpdatesService.errorText ? Theme.orange : UpdatesService.hasUpdates ? Theme.accent : Theme.green
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((32) * FontConfig.scale)
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 60
                    spacing: 3

                    Text {
                        width: parent.width
                        text: UpdatesService.checking ? I18n.t("Проверка…", "Checking…")
                            : UpdatesService.errorText || !UpdatesService.lastCheck ? I18n.t("Проверка недоступна", "Check unavailable")
                            : UpdatesService.hasUpdates
                                ? (UpdatesService.count + " " + pageUpdates.plural(UpdatesService.count))
                                : I18n.t("Система обновлена", "System up to date")
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((16) * FontConfig.scale)
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: UpdatesService.errorText && UpdatesService.hasUpdates
                            ? UpdatesService.errorText + " · " + pageUpdates.checkTime(UpdatesService.lastCheck)
                            : pageUpdates.checkTime(UpdatesService.lastCheck)
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((10) * FontConfig.scale)
                        elide: Text.ElideRight
                    }
                }
            }
        }

        Row {
            width: parent.width
            spacing: 10

            Rectangle {
                id: checkBtn
                function activate() { if (checkMouse.enabled) UpdatesService.refresh() }
                width: (parent.width - 10) / 2
                height: 40
                radius: 12
                property bool kbd: pageUpdates.cc.navZone === "content" && pageUpdates.cc.currentPage === "updates" && pageUpdates.cc.contentFocusIndex === 0
                readonly property bool hov: checkMouse.containsMouse
                color: (hov || kbd) ? Theme.emphasis(false, kbd, hov) : Theme.chipFill
                border.color: kbd ? Theme.accent2 : Theme.chipFillHover
                border.width: kbd ? 2 : 1
                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: UpdatesService.checking ? "󰑓" : "󰑞"
                        color: (checkBtn.hov || checkBtn.kbd) ? Theme.accentInk : Theme.accent
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((14) * FontConfig.scale)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.t("Проверить", "Check")
                        color: (checkBtn.hov || checkBtn.kbd) ? Theme.accentInk : Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((12) * FontConfig.scale)
                        font.bold: true
                    }
                }

                MouseArea {
                    id: checkMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: !UpdatesService.checking
                    onClicked: checkBtn.activate()
                }
            }

            Rectangle {
                id: upgradeBtn
                function activate() { if (upgradeMouse.enabled) UpdatesService.upgrade() }
                width: (parent.width - 10) / 2
                height: 40
                radius: 12
                property bool kbd: pageUpdates.cc.navZone === "content" && pageUpdates.cc.currentPage === "updates" && pageUpdates.cc.contentFocusIndex === 1
                readonly property bool hov: upgradeMouse.containsMouse
                color: (hov || kbd) ? Theme.accentButton(hov) : (UpdatesService.hasUpdates ? Theme.accent : Theme.chipFill)
                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰇚"
                        color: UpdatesService.hasUpdates ? Theme.accentInk : Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((14) * FontConfig.scale)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.t("Обновить", "Refresh")
                        color: UpdatesService.hasUpdates ? Theme.accentInk : Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((12) * FontConfig.scale)
                        font.bold: true
                    }
                }

                MouseArea {
                    id: upgradeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: upgradeBtn.activate()
                }
            }
        }

        Text {
            visible: UpdatesService.hasUpdates
            text: I18n.t("Пакеты (", "Packages (") + UpdatesService.count + ")"
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)
            font.bold: true
        }

        Column {
            width: parent.width
            spacing: 4

            Rectangle {
                width: parent.width
                visible: !UpdatesService.hasUpdates
                radius: 12
                color: Theme.glassEnabled ? Theme.chipFill : Theme.bg
                border.color: Theme.chipFillHover
                border.width: 1
                implicitHeight: emptyText.implicitHeight + 24

                Text {
                    id: emptyText
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    text: UpdatesService.checking ? I18n.t("Идёт проверка обновлений…", "Checking for updates…")
                        : UpdatesService.errorText || (UpdatesService.lastCheck ? I18n.t("Все пакеты актуальны", "All packages are up to date") : I18n.t("Запустите проверку", "Run a check"))
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((11) * FontConfig.scale)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }
            }

            Repeater {
                id: packagesRep
                model: UpdatesService.packages
                delegate: Rectangle {
                    id: pkgRow
                    required property var modelData
                    required property int index
                    width: updCol.width
                    radius: 10
                    border.color: Theme.chipFillHover
                    border.width: 1
                    implicitHeight: pkgText.implicitHeight + 16
                    property bool kbd: pageUpdates.cc.navZone === "content" && pageUpdates.cc.currentPage === "updates" && pageUpdates.cc.contentFocusIndex === index + 2
                    color: kbd ? Theme.emphasis(false, true, false)
                               : (Theme.glassEnabled ? Theme.chipFill : Theme.bg)
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                    Text {
                        id: pkgText
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        text: pkgRow.modelData
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((10) * FontConfig.scale)
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
