pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam
import "."
import "lock" as LockVisual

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

    // Service modules are optional: neither one participates in authentication.
    Loader { id: batterySource; asynchronous: true; source: Qt.resolvedUrl("lock/LockBattery.qml") }
    Loader { id: playbackSource; asynchronous: true; source: Qt.resolvedUrl("lock/LockPlayback.qml") }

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

                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 1)

                LockVisual.LockLayout {
                    id: face
                    anchors.fill: parent
                    timeLabel: Qt.formatDateTime(clock.date, "HH:mm")
                    dateLabel: root.dateLabel()
                    batteryPercent: batterySource.item?.percent ?? -1
                    charging: batterySource.item?.charging ?? false
                    mediaPlaying: playbackSource.item?.playing ?? false

                    GlassSurface {
                        id: card
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: Math.max(1, Math.min(Math.max(320, Math.round(380 * face.uiScale)), surface.width - 24))
                        Layout.preferredHeight: cardCol.implicitHeight + 44
                        radius: Theme.materialActive ? 24 : Theme.glassEnabled ? 20 : 6
                        readonly property color inkBase: Theme.materialActive ? Theme.solidSurface : face.color
                        readingSurface: Theme.glassEnabled
                        base: Theme.glassPanelStrong
                        edge: Theme.glassEnabled && Theme.materialLight ? Theme.glassTint(Theme.fg, 0.24) : Theme.glassBorderStrong
                        borderWidth: 1
                        highlight: true

                        Column {
                            id: cardCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 22
                            spacing: face.compact ? 7 : 12

                            // Vector mark also works when no icon font is installed.
                            Item {
                                id: lockMark
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.max(20, Math.round(25 * face.uiScale * FontConfig.scale))
                                height: width
                                readonly property color ink: Theme.readableInk(Theme.accent, card.inkBase)
                                Accessible.ignored: true
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: Math.round(parent.height * 0.07)
                                    width: Math.round(parent.width * 0.43); height: Math.round(parent.height * 0.56)
                                    radius: width / 2; color: "transparent"
                                    border.width: Math.max(2, Math.round(lockMark.width * 0.08)); border.color: lockMark.ink
                                }
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: Math.round(parent.height * 0.43)
                                    width: Math.round(parent.width * 0.72); height: Math.round(parent.height * 0.51)
                                    radius: Theme.materialActive ? height * 0.35 : Theme.glassEnabled ? 3 : 1
                                    color: lockMark.ink
                                    Rectangle { anchors.centerIn: parent; width: 2; height: parent.height * 0.42; radius: 1; color: card.inkBase }
                                }
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: I18n.t("Сеанс заблокирован", "Session locked")
                                width: parent.width
                                textFormat: Text.PlainText
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                color: Theme.readableInk(Theme.fg, card.inkBase)
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((Math.round(14 * face.uiScale)) * FontConfig.scale)
                                font.bold: true
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: I18n.t("Введите пароль", "Enter the password")
                                color: Theme.readableInk(Theme.fgMuted, card.inkBase)
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((Math.max(10, Math.round(11 * face.uiScale))) * FontConfig.scale)}

                            Item { width: 1; height: 2 }

                            Rectangle {
                                width: parent.width
                                height: Math.max(42, Math.round(34 * FontConfig.scale))
                                radius: Theme.materialActive ? 12 : Theme.glassEnabled ? 10 : 4
                                color: Qt.tint(face.color, Theme.glassEnabled ? Theme.glassTint(Theme.fg, 0.08) : Theme.chipFill)
                                border.width: pwField.activeFocus ? 2 : 1
                                border.color: root.errorText !== "" ? Theme.readableInk(Theme.red, color)
                                    : pwField.activeFocus ? Theme.readableInk(Theme.accent, color) : Theme.readableInk(Theme.overlay, color)
                                Behavior on border.color { enabled: Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }

                                TextField {
                                    id: pwField
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    placeholderText: I18n.t("Пароль", "Password")
                                    placeholderTextColor: Theme.readableInk(Theme.fgMuted, parent.color)
                                    color: Theme.readableInk(Theme.fg, parent.color)
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((12) * FontConfig.scale)
                                    echoMode: TextInput.Password
                                    passwordCharacter: "•"
                                    background: null
                                    selectByMouse: true
                                    enabled: !root.authenticating && !root.unlocked
                                    focus: true
                                    onActiveFocusChanged: if (activeFocus) Qt.callLater(face.reveal, pwField)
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
                                color: Theme.readableInk(root.authenticating ? Theme.fgMuted : Theme.red, card.inkBase)
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((Math.max(10, Math.round(11 * face.uiScale))) * FontConfig.scale)
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                            }

                            Rectangle {
                                width: parent.width
                                height: Math.max(40, Math.round(30 * FontConfig.scale))
                                radius: Theme.materialActive ? height / 2 : Theme.glassEnabled ? 10 : 4
                                readonly property bool active: root.password.length > 0 && !root.authenticating && !root.unlocked
                                color: active ? (unlockMouse.containsMouse ? Theme.accent2 : Theme.accent)
                                    : Qt.tint(face.color, Theme.glassEnabled ? Theme.glassTint(Theme.fg, 0.12) : Theme.chipFill)
                                Behavior on color { enabled: Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }

                                Text {
                                    anchors.centerIn: parent
                                    text: root.authenticating ? I18n.t("Проверка…", "Checking…") : I18n.t("Разблокировать", "Unlock")
                                    color: Theme.readableInk(parent.active ? Theme.bg : Theme.fgMuted, parent.color)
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
