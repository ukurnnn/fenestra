pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "CompositorEnvironment.js" as Env
import Quickshell.Wayland
import "."
import "lock" as LockVisual

ShellRoot {
    id: root

    // Only the focused lock surface holds typed characters. Never mirror them
    // into a second surface or accept them before ext-session-lock confirms.
    property bool sleeping: false
    property bool submitted: false
    readonly property bool protectedSeat: lock.locked && lock.secure && !root.unlocked
    readonly property bool canType: protectedSeat && !sleeping && !authenticating
    signal clearFields()
    onProtectedSeatChanged: if (!protectedSeat) { submitted = false; clearFields() }

    LockVisual.SeatKeyboard {
        id: keyboard
        backend: Env.select(Quickshell.env("XDG_CURRENT_DESKTOP"), Quickshell.env("NIRI_SOCKET"),
                            Quickshell.env("XDG_RUNTIME_DIR"), Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE"))
    }

    function sleepChanged(preparing) {
        // A PAM success queued before suspend must not unlock after resume.
        submitted = false
        clearFields()
        sleeping = preparing
        if (!preparing) keyboard.refresh()
    }
    Process {
        running: root.protectedSeat
        command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1",
                  "--object-path", "/org/freedesktop/login1"]
        stdout: SplitParser {
            onRead: line => {
                const signal = line.match(/org\.freedesktop\.login1\.Manager\.PrepareForSleep \((true|false),?\)/)
                if (signal) root.sleepChanged(signal[1] === "true")
            }
        }
        onExited: if (root.sleeping) root.sleepChanged(false)
    }

    readonly property string errorText: auth.errorText
    readonly property bool authenticating: auth.authenticating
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

    function submitPassword(field) {
        if (!root.canType || !field.text.length) return
        const pw = field.text
        root.clearFields()
        root.submitted = true
        auth.submit(pw)
    }

    LockVisual.LockAuth {
        id: auth
        onAuthenticated: {
            if (!root.submitted || !root.protectedSeat || root.sleeping) return
            root.submitted = false
            root.unlocked = true
            lock.locked = false
            exitTimer.restart()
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
                        Layout.alignment: Qt.AlignCenter
                        Layout.preferredWidth: Math.max(1, Math.min(Math.max(340, Math.round(430 * face.uiScale)), surface.width - 32))
                        Layout.preferredHeight: cardCol.implicitHeight + 44
                        radius: Theme.materialActive ? 24 : Theme.glassEnabled ? 22 : 6
                        transform: Translate {
                            property real offset: 0
                            y: Theme.motionEnabled ? offset : 0
                            NumberAnimation on offset {
                                running: Theme.motionEnabled
                                from: 10; to: 0; duration: Theme.motionEnter; easing.type: Easing.OutCubic
                            }
                        }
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
                                font.pixelSize: Math.round((face.compact ? 14 : 18) * FontConfig.scale)
                                font.bold: true
                            }

                            Rectangle {
                                width: parent.width
                                height: Math.max(48, Math.round(34 * FontConfig.scale))
                                radius: Theme.materialActive ? 12 : Theme.glassEnabled ? 10 : 4
                                color: Qt.tint(face.color, Theme.glassEnabled ? Theme.glassTint(Theme.fg, 0.08) : Theme.chipFill)
                                border.width: pwField.activeFocus ? 2 : 1
                                border.color: root.errorText !== "" && !pwField.length ? Theme.readableInk(Theme.red, color)
                                    : pwField.activeFocus ? Theme.readableInk(Theme.accent, color) : Theme.readableInk(Theme.overlay, color)
                                Behavior on border.color { enabled: Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }

                                TextInput {
                                    id: pwField
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: layoutButton.width + 16
                                    clip: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    Accessible.name: I18n.t("Пароль", "Password")
                                    cursorDelegate: Rectangle {
                                        width: 1; color: pwField.color
                                        visible: pwField.activeFocus && pwField.length > 0
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: !pwField.length && !pwField.inputMethodComposing
                                        text: pwField.Accessible.name
                                        font: pwField.font
                                        color: Theme.readableInk(Theme.fgMuted, pwField.parent.color)
                                    }
                                    color: Theme.readableInk(Theme.fg, parent.color)
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round(14 * FontConfig.scale)
                                    echoMode: TextInput.Password
                                    passwordCharacter: "•"
                                    passwordMaskDelay: 0
                                    inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                                    selectByMouse: false
                                    enabled: root.canType
                                    focus: true
                                    onActiveFocusChanged: {
                                        if (activeFocus) Qt.callLater(face.reveal, pwField)
                                        else clear()
                                    }
                                    onAccepted: root.submitPassword(pwField)
                                    Keys.onEscapePressed: event => { clear(); event.accepted = true }
                                    Keys.onPressed: event => {
                                        if (event.key === Qt.Key_Space && (event.modifiers & Qt.ControlModifier)) {
                                            keyboard.next()
                                            event.accepted = true
                                        }
                                    }
                                }
                                Rectangle {
                                    id: layoutButton
                                    anchors.right: parent.right; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 46; height: 30
                                    radius: Theme.materialActive ? 15 : Theme.glassEnabled ? 7 : 3
                                    color: Theme.glassTint(Theme.accent, layoutMouse.containsMouse ? 0.26 : 0.13)
                                    Accessible.role: Accessible.Button
                                    Accessible.name: I18n.t("Сменить раскладку", "Switch keyboard layout")
                                    Text {
                                        anchors.centerIn: parent
                                        text: keyboard.label
                                        font.family: FontConfig.family; font.bold: true; font.pixelSize: 13
                                        color: Theme.readableInk(Theme.accent, pwField.parent.color)
                                    }
                                    MouseArea {
                                        id: layoutMouse
                                        anchors.fill: parent
                                        enabled: keyboard.canSwitch && root.canType
                                        hoverEnabled: true
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: { keyboard.next(); pwField.forceActiveFocus() }
                                    }
                                }
                            }

                            Text {
                                width: parent.width
                                visible: !root.authenticating && !pwField.length && root.errorText !== ""
                                text: root.errorText
                                textFormat: Text.PlainText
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
                                readonly property bool active: pwField.length > 0 && root.canType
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
                                    onClicked: root.submitPassword(pwField)
                                }
                            }
                        }
                    }
                }

                Connections {
                    target: root
                    function onClearFields() { pwField.clear() }
                    function onCanTypeChanged() {
                        if (root.canType) Qt.callLater(surface.restoreFocus)
                    }
                }
                function restoreFocus() {
                    if (root.canType) pwField.forceActiveFocus()
                }

                Component.onCompleted: restoreFocus()
            }
        }
    }
}
