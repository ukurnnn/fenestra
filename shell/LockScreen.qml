pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam
import "."

ShellRoot {
    id: root

    readonly property string userName: {
        var u = Quickshell.env("USER")
        return (u && u !== "") ? u : I18n.t("Пользователь", "User")
    }

    property string password: ""
    property string errorText: ""
    property bool authenticating: false
    property string pendingPassword: ""
    property bool _responded: false
    property int _pamError: -1
    property bool unlocked: false

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    function dateLabel() {
        return I18n.dateLong(clock.date)
    }

    function submitPassword() {
        if (root.authenticating || root.unlocked) return
        var pw = root.password
        if (pw.length === 0) return
        root.password = ""
        root.errorText = ""
        root.pendingPassword = pw
        root._responded = false
        root._pamError = -1
        root.authenticating = true
        if (!pam.start()) {
            root.authenticating = false
            root.pendingPassword = ""
            root.errorText = I18n.t("Не удалось запустить проверку PAM", "Could not start PAM check")
        }
    }

    function unlockNow() {
        if (root.unlocked) return
        root.unlocked = true
        root.authenticating = false
        root.password = ""
        root.errorText = ""
        root.pendingPassword = ""
        lock.locked = false
        exitTimer.restart()
    }

    PamContext {
        id: pam
        config: "quickshell"
        user: root.userName

        onPamMessage: {
            if (root.pendingPassword !== "" && pam.responseRequired) {
                let pw = root.pendingPassword
                root.pendingPassword = ""
                root._responded = true
                pam.respond(pw)
            }
        }

        onError: function(error) {
            root._pamError = error
        }

        onCompleted: function(result) {
            root.pendingPassword = ""
            root.authenticating = false
            if (result === PamResult.Success) {
                root.unlockNow()
                return
            }
            root.password = ""
            if (result === PamResult.MaxTries) root.errorText = I18n.t("Слишком много попыток входа", "Too many sign-in attempts")
            else if (root._responded) root.errorText = I18n.t("Неверный пароль", "Incorrect password")
            else if (root._pamError === PamError.StartFailed) root.errorText = I18n.t("Не удалось запустить проверку PAM", "Could not start PAM check")
            else root.errorText = I18n.t("Ошибка проверки пароля", "Password check failed")
        }
    }

    Timer {
        id: exitTimer
        interval: 450
        repeat: false
        onTriggered: Qt.quit()
    }

    WlSessionLock {
        id: lock
        locked: true

        surface: Component {
            WlSessionLockSurface {
                id: surface

                readonly property real uiScale: Math.max(0.75, Math.min(1.35, Math.min(width / 1440, height / 900)))
                color: Theme.materialActive ? Theme.solidBg : Theme.bg

                Rectangle {
                    anchors.fill: parent
                    color: Theme.materialActive ? Theme.solidBg : Theme.bg
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 32, Math.max(card.width, 560 * surface.uiScale))
                    spacing: 0

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Qt.formatDateTime(clock.date, "HH:mm")
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((Math.round(92 * surface.uiScale)) * FontConfig.scale)
                        font.bold: true
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 2
                        text: root.dateLabel()
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((Math.round(18 * surface.uiScale)) * FontConfig.scale)}

                    Item { Layout.preferredHeight: Math.round(34 * surface.uiScale) }

                    GlassSurface {
                        id: card
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: Math.min(Math.round(380 * surface.uiScale), surface.width - 48)
                        Layout.preferredHeight: cardCol.implicitHeight + 44
                        radius: 20
                        base: Theme.glassPanelStrong
                        edge: Theme.glassBorderStrong
                        borderWidth: 1
                        highlight: true

                        Column {
                            id: cardCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 22
                            spacing: 12

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "󰌾"
                                color: Theme.accent
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((Math.round(26 * surface.uiScale)) * FontConfig.scale)}

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.userName
                                color: Theme.fg
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((Math.round(14 * surface.uiScale)) * FontConfig.scale)
                                font.bold: true
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: I18n.t("Введите пароль", "Enter the password")
                                color: Theme.fgMuted
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((Math.max(10, Math.round(11 * surface.uiScale))) * FontConfig.scale)}

                            Item { width: 1; height: 2 }

                            Rectangle {
                                width: parent.width
                                height: 40
                                radius: 10
                                color: Theme.chipFill
                                border.width: pwField.activeFocus ? 2 : 1
                                border.color: pwField.activeFocus
                                    ? Theme.accent
                                    : (root.errorText !== "" ? Theme.red : Theme.chipFillHover)
                                Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                TextField {
                                    id: pwField
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    placeholderText: I18n.t("Пароль", "Password")
                                    placeholderTextColor: Theme.fgMuted
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((12) * FontConfig.scale)
                                    echoMode: TextInput.Password
                                    passwordCharacter: "•"
                                    background: null
                                    selectByMouse: true
                                    enabled: !root.authenticating && !root.unlocked
                                    focus: true
                                    text: root.password

                                    onTextEdited: root.password = text
                                    onAccepted: root.submitPassword()

                                    Keys.onPressed: function(event) {
                                        if (event.key === Qt.Key_Escape) {
                                            if (pwField.text !== "") {
                                                pwField.text = ""
                                                root.password = ""
                                            }
                                            event.accepted = true
                                        }
                                    }
                                }
                            }

                            Text {
                                width: parent.width
                                visible: root.authenticating || root.errorText !== ""
                                text: root.authenticating ? I18n.t("Проверка…", "Checking…") : root.errorText
                                color: root.authenticating ? Theme.fgMuted : Theme.red
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((Math.max(10, Math.round(11 * surface.uiScale))) * FontConfig.scale)
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                            }

                            Rectangle {
                                width: parent.width
                                height: 38
                                radius: 10
                                readonly property bool active: root.password.length > 0 && !root.authenticating && !root.unlocked
                                color: active ? (unlockMouse.containsMouse ? Theme.accent2 : Theme.accent) : Theme.chipFill
                                opacity: active ? 1 : 0.65
                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                                Text {
                                    anchors.centerIn: parent
                                    text: root.authenticating ? I18n.t("Проверка…", "Checking…") : I18n.t("Разблокировать", "Unlock")
                                    color: parent.active ? Theme.bg : Theme.fgMuted
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((12) * FontConfig.scale)
                                    font.bold: true
                                }

                                MouseArea {
                                    id: unlockMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: parent.active
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: root.submitPassword()
                                }
                            }
                        }
                    }
                }

                Connections {
                    target: root
                    function onPasswordChanged() {
                        if (root.password === "" && pwField.text !== "") pwField.text = ""
                    }
                    function onAuthenticatingChanged() {
                        if (!root.authenticating && !root.unlocked && !root.password.length)
                            Qt.callLater(function() { if (!root.unlocked) pwField.forceActiveFocus() })
                    }
                }

                Component.onCompleted: pwField.forceActiveFocus()
            }
        }
    }
}
