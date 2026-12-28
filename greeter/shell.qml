pragma ComponentBehavior: Bound
// Separate login-seat UI. Never import the user-session singleton graph here.
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as C
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd

ShellRoot {
    id: root

    // Fenestra palette roles, with a self-contained fallback for the greetd user.
    // The exported palette is data, never QML or a script from the user's session.
    property var paletteData: ({})
    readonly property var fallback: ({ bg: "#1e1e2e", surface: "#313244", surface1: "#45475a",
        fg: "#cdd6f4", fgMuted: "#a6adc8", accent: "#89b4fa", red: "#f38ba8",
        materialBorder: "#6c7086", materialOnPrimary: "#1e1e2e" })
    function role(name) {
        const value = root.paletteData[name]
        return typeof value === "string" && /^#[0-9a-f]{6}$/i.test(value) ? value : root.fallback[name]
    }
    function luminance(c) {
        function linear(v) { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }
    function contrast(a, b) {
        const la = root.luminance(a), lb = root.luminance(b)
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05)
    }
    function readable(candidate, background, minimum) {
        if (root.contrast(candidate, background) >= minimum) return candidate
        const white = Qt.rgba(1, 1, 1, 1), black = Qt.rgba(0, 0, 0, 1)
        return root.contrast(white, background) > root.contrast(black, background) ? white : black
    }
    readonly property color canvas: role("bg")
    readonly property color card: role("surface")
    readonly property color field: role("bg")
    readonly property color raised: role("surface1")
    readonly property color ink: readable(Qt.color(role("fg")), card, 4.5)
    readonly property color muted: readable(Qt.color(role("fgMuted")), card, 4.5)
    readonly property color fieldInk: readable(ink, field, 4.5)
    readonly property color fieldMuted: readable(muted, field, 4.5)
    readonly property color accent: role("accent")
    readonly property color accentInk: readable(Qt.color(role("materialOnPrimary")), accent, 4.5)
    readonly property color border: role("materialBorder")
    readonly property color danger: readable(Qt.color(role("red")), card, 4.5)
    readonly property color clockInk: readable(Qt.color(role("fg")), canvas, 4.5)
    readonly property color labelInk: readable(Qt.color(role("fgMuted")), canvas, 4.5)
    readonly property color wallpaperInk: luminance(canvas) < 0.18 ? "#ffffff" : "#000000"
    // Bound the scrim by contrast against the worst possible wallpaper pixel,
    // rather than making the entire display opaque for a bright photograph.
    readonly property real wallpaperScrim: {
        const v = root.wallpaperInk.r
        for (let alpha = 0.58; alpha < 1; alpha += 0.01) {
            const worst = Qt.rgba(root.canvas.r * alpha + v * (1 - alpha),
                root.canvas.g * alpha + v * (1 - alpha), root.canvas.b * alpha + v * (1 - alpha), 1)
            if (root.contrast(root.wallpaperInk, worst) >= 4.6) return alpha
        }
        return 1
    }
    function scrim(alpha) { return Qt.rgba(root.canvas.r, root.canvas.g, root.canvas.b, alpha) }
    readonly property string typeface: "JetBrains Mono"
    readonly property string style: ["material", "classic"].includes(Quickshell.env("GREETER_STYLE"))
        ? Quickshell.env("GREETER_STYLE") : "glass"
    readonly property bool glass: style === "glass"
    readonly property bool material: style === "material"
    readonly property bool motion: Quickshell.env("GREETER_REDUCED_MOTION") !== "1"
        && Quickshell.env("QT_QUICK_CONTROLS_REDUCE_MOTION") !== "1"
    readonly property int controlRadius: material ? 14 : glass ? 11 : 4
    readonly property color rim: glass ? Qt.tint(card, Qt.rgba(ink.r, ink.g, ink.b, 0.22)) : border
    readonly property bool russian: Quickshell.env("GREETER_LANGUAGE") !== "en"
    function tr(ru, en) { return root.russian ? ru : en }

    Process {
        running: true
        command: ["python3", "-I", "-B", "-S",
            decodeURIComponent(String(Qt.resolvedUrl("palette.py")).replace(/^file:\/\//, "")),
            "read", "--legacy-dir", "/var/lib/greeter", "--appearance"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const appearance = JSON.parse(this.text)
                    root.wallpaperPath = appearance.wallpaper || ""
                    const parsed = appearance.palette
                    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) root.paletteData = parsed
                } catch (_error) {}
            }
        }
    }

    property string wallpaperPath: ""

    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property string clockTime: Qt.formatDateTime(clock.date, "HH:mm")
    readonly property string clockDate: clock.date.toLocaleDateString(Qt.locale(russian ? "ru_RU" : "en_US"), "dddd, d MMMM")
    SeatKeyboard { id: keyboard; backend: Quickshell.env("GREETER_COMPOSITOR") || "" }
    Loader { id: battery; asynchronous: true; source: Qt.resolvedUrl("LockBattery.qml") }
    Loader { id: network; asynchronous: true; source: Qt.resolvedUrl("NetworkStatus.qml") }

    // Session desktop IDs/argv come only from the existing launcher discovery.
    property var sessions: []
    property var selectedSession: null
    property bool sessionsLoaded: false
    property bool pickedByUser: false
    property string savedSession: ""
    property string xkbLayout: "us"
    function restoreSelection() {
        if (root.pickedByUser) return
        root.selectedSession = root.sessions.find(s => s.id === root.savedSession)
            || root.sessions.find(s => s.name === root.savedSession) || root.sessions[0] || null
    }
    Process {
        running: true
        command: ["python3", "-I", "-B", "-S", decodeURIComponent(String(Qt.resolvedUrl("sessions.py")).replace(/^file:\/\//, ""))]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(this.text)
                    root.sessions = Array.isArray(list) ? list : []
                } catch (_error) { root.sessions = [] }
                root.sessionsLoaded = true
                root.restoreSelection()
            }
        }
        onExited: code => { if (code !== 0) root.sessionsLoaded = true }
    }
    FileView {
        id: lastSessionFile
        path: "/var/lib/greeter/.last-session"
        atomicWrites: true; preload: true; printErrors: false
        onLoaded: { root.savedSession = this.text().trim(); root.restoreSelection() }
    }
    property bool userEdited: false
    FileView {
        id: lastUserFile
        path: "/var/lib/greeter/.last-user"
        atomicWrites: true; preload: true; printErrors: false
        onLoaded: {
            const remembered = this.text().trim()
            if (remembered && !root.userEdited && !root.inAttempt) {
                userField.text = remembered
                responseField.forceActiveFocus()
            }
        }
    }

    // Authentication is exclusively performed by greetd/PAM. No local password
    // checks, test-mode bypass, logging of secrets, or shell-evaluated sessions.
    property bool inAttempt: false
    property bool promptPending: false
    property bool echoResponse: false
    property bool showSecret: false
    property bool launching: false
    property bool authError: false
    property string pendingSecret: ""
    property string attemptUser: ""
    property var attemptSession: null
    property string attemptLayout: "us"
    property string promptLabel: ""
    property string statusText: ""
    readonly property bool startingSession: root.launching || Greetd.state === GreetdState.ReadyToLaunch
        || Greetd.state === GreetdState.Launching || Greetd.state === GreetdState.Launched
    readonly property bool canRespond: Greetd.available && !root.startingSession &&
        (root.promptPending || (!root.inAttempt && Greetd.state === GreetdState.Inactive && root.selectedSession !== null))
    readonly property string idleHint: !Greetd.available ? root.tr("Служба greetd недоступна", "greetd is unavailable")
        : !root.sessionsLoaded ? root.tr("Поиск сеансов…", "Finding sessions…")
        : !root.selectedSession ? root.tr("Нет доступных Wayland-сеансов", "No available Wayland sessions")
        : ""

    function clearResponse() {
        root.pendingSecret = ""
        responseField.clear()
        root.showSecret = false
    }
    function resetAttempt() {
        launchTimer.stop()
        root.clearResponse()
        root.inAttempt = false
        root.promptPending = false
        root.echoResponse = false
        root.launching = false
        root.promptLabel = ""
        root.attemptUser = ""
        root.attemptSession = null
    }
    function cancel() {
        if (!root.inAttempt || root.startingSession) return
        root.resetAttempt()
        root.authError = false
        root.statusText = root.tr("Вход отменён", "Sign-in cancelled")
        Greetd.cancelSession()
        responseField.forceActiveFocus()
    }
    function sendResponse(value) {
        // Clear all UI/queued copies before sending. A subsequent challenge
        // receives fresh input, not a replay of the initial password.
        root.promptPending = false
        root.clearResponse()
        root.statusText = root.tr("Проверка данных…", "Verifying credentials…")
        Greetd.respond(value)
    }
    function submit() {
        if (!root.canRespond) return
        if (root.promptPending) {
            root.sendResponse(responseField.text)
            return
        }
        const user = userField.text.trim()
        if (!user) {
            root.authError = true
            root.statusText = root.tr("Введите имя пользователя", "Enter your username")
            userField.forceActiveFocus()
            return
        }
        if (!responseField.text) {
            root.authError = true
            root.statusText = root.tr("Введите пароль", "Enter your password")
            responseField.forceActiveFocus()
            return
        }
        root.attemptUser = user
        root.attemptSession = root.selectedSession
        root.attemptLayout = root.xkbLayout
        root.pendingSecret = responseField.text
        responseField.clear()
        root.showSecret = false
        root.inAttempt = true
        root.authError = false
        root.statusText = root.tr("Проверка данных…", "Verifying credentials…")
        Greetd.createSession(user)
    }
    Connections {
        target: Greetd
        function onStateChanged() {
            if (Greetd.state === GreetdState.Inactive && root.inAttempt) root.resetAttempt()
        }
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (!root.inAttempt) return
            root.authError = error
            if (message) root.statusText = message
            if (!responseRequired) return
            // Never send a password to a visible/non-secret PAM question.
            if (!echoResponse && root.pendingSecret !== "") {
                root.sendResponse(root.pendingSecret)
                return
            }
            root.clearResponse()
            root.promptPending = true
            root.echoResponse = echoResponse
            root.promptLabel = message || root.tr("Ответ на запрос входа", "Authentication response")
            responseField.forceActiveFocus()
        }
        function onAuthFailure(message) {
            root.resetAttempt()
            root.authError = true
            root.statusText = message || root.tr("Не удалось подтвердить данные", "Authentication failed")
            responseField.forceActiveFocus()
        }
        function onReadyToLaunch() {
            // Launch only the user/session snapshot held for this authenticated request.
            root.clearResponse()
            root.promptPending = false
            if (!root.inAttempt || !root.attemptSession) { Greetd.cancelSession(); return }
            root.statusText = root.tr("Запуск сеанса…", "Starting session…")
            lastUserFile.setText(root.attemptUser)
            lastSessionFile.setText(root.attemptSession.id)
            launchTimer.restart()
        }
        function onError(message) {
            root.resetAttempt()
            root.authError = true
            root.statusText = root.tr("Ошибка greetd: ", "greetd error: ") + message
            responseField.forceActiveFocus()
        }
    }
    Timer {
        id: launchTimer
        interval: 120
        onTriggered: {
            const selection = root.attemptSession
            if (!root.inAttempt || !selection || root.launching || Greetd.state !== GreetdState.ReadyToLaunch) return
            root.launching = true
            Greetd.launch(selection.argv, ["XDG_SESSION_TYPE=wayland", "XKB_DEFAULT_LAYOUT=" + root.attemptLayout,
                "DESKTOP_SESSION=" + selection.id, "XDG_SESSION_DESKTOP=" + selection.desktop.split(":")[0],
                "XDG_CURRENT_DESKTOP=" + selection.desktop], true)
        }
    }

    // Local templates share the shell's palette, radius and motion
    // without requiring a logged-in user's Theme/Automation/Compositor services.
    component ScrollThumb: C.ScrollBar {
        implicitWidth: 5
        visible: size < 1
        contentItem: Rectangle { radius: 2; color: root.muted }
    }
    component ActionButton: C.Button {
        id: ctl
        property bool primary: false
        implicitWidth: implicitContentWidth + leftPadding + rightPadding
        implicitHeight: 46
        padding: 14
        hoverEnabled: true
        activeFocusOnTab: true
        font.family: root.typeface
        font.pixelSize: 13
        font.weight: Font.DemiBold
        opacity: enabled ? 1 : 0.55
        contentItem: Text {
            text: ctl.text
            font: ctl.font
            color: ctl.primary ? root.accentInk : root.readable(root.ink, ctl.hovered || ctl.down ? root.raised : root.field, 4.5)
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            radius: root.material && ctl.primary ? height / 2 : root.controlRadius
            color: ctl.primary ? root.accent : ctl.hovered || ctl.down ? root.raised : root.field
            border.width: ctl.activeFocus ? 2 : 1
            border.color: ctl.activeFocus ? root.readable(root.accent, color, 3) : ctl.primary ? root.accent : root.border
            Behavior on color { enabled: root.motion; ColorAnimation { duration: 120 } }
        }
    }
    component InputField: C.TextField {
        id: ctl
        implicitHeight: 48
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        // Keep a steady caret without repainting a full-screen window at idle.
        cursorDelegate: Rectangle { width: 1; color: root.fieldInk; visible: ctl.activeFocus }
        leftPadding: 14; rightPadding: 14
        font.family: root.typeface; font.pixelSize: 14
        color: root.fieldInk; placeholderTextColor: root.fieldMuted
        selectionColor: root.accent; selectedTextColor: root.accentInk
        selectByMouse: true
        activeFocusOnTab: true
        background: Rectangle {
            radius: root.controlRadius; color: root.field
            border.color: ctl.activeFocus ? root.readable(root.accent, color, 3) : root.border
            border.width: ctl.activeFocus ? 2 : 1
        }
    }
    component Choice: C.ComboBox {
        id: ctl
        implicitHeight: 44
        font.family: root.typeface; font.pixelSize: 12
        leftPadding: 12; rightPadding: 34
        activeFocusOnTab: true
        opacity: enabled ? 1 : 0.55
        contentItem: Text {
            textFormat: Text.PlainText; text: ctl.displayText
            color: root.fieldInk; font: ctl.font
            elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter
        }
        indicator: Text {
            x: ctl.width - width - 12; y: (ctl.height - height) / 2
            text: "⌄"; font.pixelSize: 18; color: root.fieldMuted
        }
        background: Rectangle {
            radius: root.controlRadius; color: root.field
            border.width: ctl.activeFocus ? 2 : 1
            border.color: ctl.activeFocus ? root.readable(root.accent, color, 3) : root.border
        }
        delegate: C.ItemDelegate {
            id: rowDelegate
            required property int index
            required property var model
            width: ctl.availableWidth + ctl.leftPadding + ctl.rightPadding - 8
            implicitHeight: 38
            padding: 8
            hoverEnabled: true
            text: ctl.textRole ? rowDelegate.model[ctl.textRole] : rowDelegate.model.modelData
            font: ctl.font
            highlighted: ctl.highlightedIndex === index
            contentItem: Text {
                textFormat: Text.PlainText; text: rowDelegate.text; font: rowDelegate.font
                color: rowDelegate.highlighted ? root.accentInk : root.fieldInk
                elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle { radius: 8; color: rowDelegate.highlighted ? root.accent : root.field }
        }
        popup: C.Popup {
            y: ctl.height + 4; width: ctl.width; margins: 6
            implicitHeight: Math.min(contentItem.implicitHeight + 8, 200)
            padding: 4
            contentItem: ListView {
                clip: true
                implicitHeight: contentHeight
                model: ctl.popup.visible ? ctl.delegateModel : null
                currentIndex: ctl.highlightedIndex
                C.ScrollBar.vertical: ScrollThumb {}
            }
            background: Rectangle { radius: root.controlRadius; color: root.field; border.color: root.border }
        }
    }

    Process { id: rebootProc; command: ["systemctl", "reboot"] }
    Process { id: poweroffProc; command: ["systemctl", "poweroff"] }
    component HoldButton: ActionButton {
        id: ctl
        signal held()
        property real progress: 0
        enabled: !root.inAttempt && !root.startingSession
        onDownChanged: {
            hold.stop()
            progress = 0
            if (down && enabled) hold.start()
        }
        onEnabledChanged: if (!enabled) { hold.stop(); progress = 0 }
        NumberAnimation {
            id: hold; target: ctl; property: "progress"; from: 0; to: 1; duration: 900
            onFinished: {
                if (ctl.down && ctl.enabled) ctl.held()
                ctl.progress = 0
            }
        }
        Rectangle {
            anchors.left: parent.left; anchors.bottom: parent.bottom
            anchors.leftMargin: 8; anchors.bottomMargin: 4
            height: 3; width: Math.max(0, (parent.width - 16) * (root.motion ? ctl.progress : ctl.down ? 1 : 0))
            radius: 2; color: root.accent
        }
    }

    // A single conversation and a single keyboard-exclusive form, even when
    // the compositor removes the last focused output. Other screens are passive.
    property string preferredOutput: ""
    readonly property var activeOutput: Quickshell.screens.find(s => s.name === root.preferredOutput)
        ?? Quickshell.screens[0] ?? null
    onActiveOutputChanged: {
        root.showSecret = false
        if (responseField) responseField.clear()
        if (root.inAttempt && !root.startingSession) root.cancel()
        Qt.callLater(function() {
            if (userField.text && responseField.enabled) responseField.forceActiveFocus()
            else userField.forceActiveFocus()
        })
    }
    Variants {
        model: Quickshell.screens.filter(s => s !== root.activeOutput)
        PanelWindow {
            id: secondary
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-greeter-secondary"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: root.canvas
            Column {
                anchors.centerIn: parent; spacing: 20
                SeatBrand {
                    anchors.horizontalCenter: parent.horizontalCenter
                    family: root.typeface; ink: root.clockInk; accent: root.accent
                }
                ActionButton {
                    text: root.tr("Войти на этом экране", "Sign in here")
                    onClicked: root.preferredOutput = secondary.modelData.name
                }
            }
        }
    }

    PanelWindow {
        screen: root.activeOutput
        visible: root.activeOutput !== null
        anchors { top: true; bottom: true; left: true; right: true }
        color: root.canvas
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-greeter"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore

        Item {
            id: viewport
            anchors.fill: parent
            readonly property bool wide: width >= 790 && height >= 450
            readonly property bool compact: height < 700 || width < 600
            readonly property bool low: height < 590
            readonly property real edge: low ? 10 : compact ? 16 : 34
            Loader {
                id: folds
                anchors.fill: parent
                active: !wallpaper.visible && root.style !== "classic"
                asynchronous: true
                Component.onCompleted: setSource(Qt.resolvedUrl("SeatBackdrop.qml"), {
                    base: Qt.binding(() => root.canvas), accent: Qt.binding(() => root.accent), style: root.style
                })
            }
            Image {
                id: wallpaper
                anchors.fill: parent
                visible: status === Image.Ready
                source: root.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 1920; sourceSize.height: 1080
                asynchronous: true
            }
            Rectangle {
                anchors.fill: parent
                visible: wallpaper.visible
                gradient: Gradient {
                    orientation: viewport.wide ? Gradient.Horizontal : Gradient.Vertical
                    GradientStop { position: 0; color: root.scrim(root.wallpaperScrim) }
                    GradientStop { position: 0.54; color: root.scrim(root.wallpaperScrim) }
                    GradientStop { position: 0.82; color: root.scrim(0.30) }
                    GradientStop { position: 1; color: root.scrim(root.wallpaperScrim) }
                }
            }
            readonly property color sceneInk: wallpaper.visible ? root.wallpaperInk : root.clockInk
            readonly property color sceneMuted: wallpaper.visible ? root.wallpaperInk : root.labelInk

            RowLayout {
                id: header
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: viewport.edge
                spacing: 12
                SeatBrand {
                    family: root.typeface; ink: viewport.sceneInk; accent: root.accent
                    compact: viewport.width < 465
                }
                Item { Layout.fillWidth: true }
                Text {
                    visible: viewport.low && !viewport.wide && viewport.width >= 410
                    text: root.clockTime
                    font.family: root.typeface; font.pixelSize: 15; color: viewport.sceneInk
                }
                Rectangle {
                    implicitHeight: 38
                    implicitWidth: indicators.implicitWidth + 26
                    radius: root.material ? 19 : root.controlRadius
                    color: root.card; border.color: root.rim
                    RowLayout {
                        id: indicators
                        anchors.centerIn: parent
                        spacing: 12
                        Rectangle {
                            implicitHeight: 8; implicitWidth: 8; radius: 4
                            visible: link.visible
                            color: network.item?.state === 1 ? root.readable(root.accent, root.card, 3) : root.muted
                        }
                        Text {
                            id: link
                            visible: viewport.width > 350
                            text: network.item?.state === 1 ? root.tr("В сети", "Connected")
                                : network.item?.state === 0 ? root.tr("Нет сети", "Offline") : root.tr("Сеть —", "Network —")
                            font.family: root.typeface; font.pixelSize: 12; color: root.ink
                        }
                        Text {
                            visible: (battery.item?.percent ?? -1) >= 0
                            text: (battery.item?.charging ? "ϟ " : "") + (battery.item?.percent ?? 0) + "%"
                            font.family: root.typeface; font.pixelSize: 12; color: root.ink
                        }
                        Rectangle { visible: link.visible; implicitWidth: 1; implicitHeight: 15; color: root.rim }
                        C.Button {
                            id: switchKeymap
                            flat: true; padding: 2
                            implicitWidth: implicitContentWidth + 4
                            implicitHeight: implicitContentHeight + 4
                            hoverEnabled: true
                            enabled: keyboard.canSwitch && !root.startingSession
                            Accessible.name: root.tr("Сменить раскладку", "Switch keyboard layout")
                            contentItem: Text {
                                text: keyboard.label
                                color: root.readable(root.accent, root.card, 4.5)
                                font.family: root.typeface; font.pixelSize: 13; font.bold: true
                            }
                            background: Rectangle {
                                color: "transparent"; radius: 4
                                border.width: switchKeymap.activeFocus || switchKeymap.hovered ? 1 : 0
                                border.color: root.accent
                            }
                            onClicked: {
                                keyboard.next()
                                if (userField.text && responseField.enabled) responseField.forceActiveFocus()
                                else userField.forceActiveFocus()
                            }
                        }
                    }
                }
            }
            RowLayout {
                id: footer
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.margins: viewport.edge
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    visible: viewport.width >= 625
                    text: root.tr("Удерживайте кнопку питания для подтверждения", "Hold a power button to confirm")
                    font.family: root.typeface; font.pixelSize: 11; color: viewport.sceneMuted
                    elide: Text.ElideRight
                }
                Item { Layout.fillWidth: true; visible: viewport.width < 625 }
                HoldButton {
                    text: viewport.width >= 625 ? root.tr("Перезагрузить", "Restart") : root.tr("Удерж.: рестарт", "Hold restart")
                    onHeld: rebootProc.running = true
                }
                HoldButton {
                    text: viewport.width >= 625 ? root.tr("Выключить", "Power off") : root.tr("Удерж.: выкл.", "Hold power off")
                    onHeld: poweroffProc.running = true
                }
            }

            Flickable {
                id: scroll
                anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: footer.top }
                anchors.leftMargin: viewport.edge; anchors.rightMargin: viewport.edge
                anchors.topMargin: viewport.low ? 5 : 12; anchors.bottomMargin: anchors.topMargin
                clip: true
                contentWidth: width
                contentHeight: Math.max(height, main.implicitHeight)
                boundsBehavior: Flickable.StopAtBounds
                C.ScrollBar.vertical: ScrollThumb {}
                function reveal(item) {
                    const p = item.mapToItem(scroll.contentItem, 0, 0)
                    if (p.y < contentY + 4) contentY = Math.max(0, p.y - 4)
                    else if (p.y + item.height > contentY + height - 4)
                        contentY = Math.min(contentHeight - height, p.y + item.height - height + 4)
                }
                GridLayout {
                    id: main
                    width: Math.min(scroll.width - 4, viewport.wide ? 1020 : 440)
                    x: (scroll.width - width) / 2
                    y: Math.max(0, (scroll.height - implicitHeight) / 2)
                    height: implicitHeight
                    columns: viewport.wide ? 2 : 1
                    columnSpacing: viewport.compact ? 20 : 54
                    rowSpacing: viewport.compact ? 12 : 22

                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: viewport.wide || !viewport.low
                        Layout.minimumWidth: viewport.wide ? 240 : 0
                        Layout.alignment: Qt.AlignVCenter
                        spacing: viewport.compact ? 4 : 10
                        Text {
                            Layout.fillWidth: true
                            text: root.clockTime
                            horizontalAlignment: viewport.wide ? Text.AlignLeft : Text.AlignHCenter
                            font.family: root.typeface
                            font.pixelSize: viewport.wide ? Math.max(52, Math.min(120, parent.width * 0.29)) : viewport.compact ? 38 : 56
                            font.weight: root.glass ? Font.Light : root.material ? Font.Medium : Font.Bold; color: viewport.sceneInk
                            fontSizeMode: Text.HorizontalFit; minimumPixelSize: 28
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.clockDate.charAt(0).toUpperCase() + root.clockDate.slice(1)
                            horizontalAlignment: viewport.wide ? Text.AlignLeft : Text.AlignHCenter
                            font.family: root.typeface; font.pixelSize: viewport.compact ? 12 : 17
                            color: viewport.sceneMuted; wrapMode: Text.Wrap
                        }
                    }
                    Rectangle {
                        id: authCard
                        Layout.fillWidth: true
                        Layout.preferredWidth: viewport.wide ? 430 : main.width
                        Layout.maximumWidth: 440
                        implicitHeight: form.implicitHeight + formMargin * 2
                        readonly property int formMargin: viewport.low ? 13 : viewport.compact ? 18 : 28
                        radius: root.material ? 28 : root.glass ? 22 : 6
                        color: root.card
                        border.color: root.rim; border.width: root.material ? 0 : 1
                        Rectangle {
                            visible: root.glass
                            height: 1; anchors.top: parent.top
                            width: parent.width - 2 * parent.radius
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: Qt.rgba(1,1,1,0.26)
                        }
                        transform: Translate {
                            id: travel
                            NumberAnimation on y {
                                running: root.motion
                                from: 12; to: 0; duration: 220; easing.type: Easing.OutCubic
                            }
                        }
                        ColumnLayout {
                            id: form
                            x: authCard.formMargin; y: authCard.formMargin
                            width: authCard.width - authCard.formMargin * 2
                            spacing: viewport.low ? 5 : viewport.compact ? 7 : 12
                            Text {
                                Layout.fillWidth: true
                                text: root.tr("Вход в систему", "Sign in")
                                font.family: root.typeface; font.pixelSize: viewport.compact ? 21 : 26
                                font.weight: Font.DemiBold; color: root.ink; wrapMode: Text.Wrap
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.tr("Имя пользователя", "Username")
                                font.family: root.typeface; font.pixelSize: 12; color: root.muted
                            }
                            InputField {
                                id: userField
                                objectName: "greeterUser"
                                Layout.fillWidth: true
                                enabled: !root.inAttempt && !root.startingSession
                                Accessible.name: root.tr("Имя пользователя", "Username")
                                inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                                onTextEdited: { root.userEdited = true; root.authError = false; root.statusText = "" }
                                onAccepted: responseField.forceActiveFocus()
                                onActiveFocusChanged: if (activeFocus) scroll.reveal(this)
                                Component.onCompleted: forceActiveFocus()
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.promptLabel || root.tr("Пароль", "Password")
                                textFormat: Text.PlainText; wrapMode: Text.Wrap
                                maximumLineCount: 3; elide: Text.ElideRight
                                font.family: root.typeface; font.pixelSize: 12; color: root.muted
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                InputField {
                                    id: responseField
                                    objectName: "greeterResponse"
                                    Layout.fillWidth: true
                                    enabled: !root.inAttempt || root.promptPending
                                    echoMode: root.showSecret || root.echoResponse ? TextInput.Normal : TextInput.Password
                                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                                    passwordMaskDelay: 0
                                    Accessible.name: root.promptLabel || root.tr("Пароль", "Password")
                                    onTextEdited: {
                                        if (root.authError && !root.inAttempt) { root.authError = false; root.statusText = "" }
                                    }
                                    onAccepted: root.submit()
                                    onActiveFocusChanged: if (activeFocus) scroll.reveal(this)
                                }
                                ActionButton {
                                    id: visibilityButton
                                    objectName: "greeterVisibility"
                                    visible: !root.echoResponse
                                    enabled: responseField.enabled
                                    text: root.showSecret ? root.tr("Скрыть", "Hide") : root.tr("Показать", "Show")
                                    onClicked: { root.showSecret = !root.showSecret; responseField.forceActiveFocus() }
                                }
                            }
                            GridLayout {
                                Layout.fillWidth: true
                                columns: width >= 300 ? 2 : 1
                                rowSpacing: 7; columnSpacing: 9
                                ColumnLayout {
                                    Layout.fillWidth: true; Layout.preferredWidth: 200; spacing: 5
                                    Text {
                                        Layout.fillWidth: true
                                        text: root.tr("Сеанс", "Session")
                                        font.family: root.typeface; font.pixelSize: 12; color: root.muted
                                    }
                                    Choice {
                                        id: sessionChoice
                                        objectName: "greeterSession"
                                        Layout.fillWidth: true
                                        enabled: !root.inAttempt && !root.startingSession && root.sessions.length > 0
                                        model: root.sessions; textRole: "name"
                                        currentIndex: root.sessions.findIndex(s => s.id === root.selectedSession?.id)
                                        displayText: root.selectedSession ? root.selectedSession.name : root.tr("Нет сеансов", "No sessions")
                                        onActivated: index => { root.pickedByUser = true; root.selectedSession = root.sessions[index] }
                                        onActiveFocusChanged: if (activeFocus) scroll.reveal(this)
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; Layout.preferredWidth: 132; spacing: 5
                                    Text {
                                        Layout.fillWidth: true
                                        text: root.tr("После входа", "After login")
                                        font.family: root.typeface; font.pixelSize: 12; color: root.muted
                                        elide: Text.ElideRight
                                    }
                                    Choice {
                                        id: layoutChoice
                                        objectName: "greeterLayout"
                                        Layout.fillWidth: true
                                        enabled: !root.inAttempt && !root.startingSession
                                        model: [{ name: "EN · US", value: "us" }, { name: "RU", value: "ru" }]
                                        textRole: "name"
                                        currentIndex: root.xkbLayout === "ru" ? 1 : 0
                                        onActivated: index => { root.xkbLayout = index === 1 ? "ru" : "us" }
                                        onActiveFocusChanged: if (activeFocus) scroll.reveal(this)
                                    }
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                visible: statusLabel.text.length > 0
                                implicitHeight: Math.max(38, statusLabel.implicitHeight + 16)
                                radius: 12; color: root.authError ? root.field : root.raised
                                border.width: root.authError ? 1 : 0; border.color: root.danger
                                Text {
                                    id: statusLabel
                                    onTextChanged: if (statusLabel.text && root.authError) Qt.callLater(scroll.reveal, statusLabel)
                                    anchors.fill: parent; anchors.margins: 8
                                    color: root.authError ? root.readable(root.danger, root.field, 4.5) : root.readable(root.muted, root.raised, 4.5)
                                    text: root.statusText || root.idleHint
                                    textFormat: Text.PlainText; wrapMode: Text.Wrap
                                    maximumLineCount: 3; elide: Text.ElideRight
                                    font.family: root.typeface; font.pixelSize: 11
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                ActionButton {
                                    objectName: "greeterCancel"
                                    visible: root.inAttempt && !root.startingSession
                                    text: root.tr("Отмена", "Cancel")
                                    onClicked: root.cancel()
                                }
                                ActionButton {
                                    objectName: "greeterSubmit"
                                    Layout.fillWidth: true
                                    primary: true; enabled: root.canRespond
                                    Layout.topMargin: 5
                                    text: root.startingSession ? root.tr("Запуск…", "Starting…")
                                        : root.promptPending ? root.tr("Ответить", "Respond")
                                        : root.inAttempt ? root.tr("Проверка…", "Verifying…") : root.tr("Войти →", "Sign in →")
                                    onClicked: root.submit()
                                    onActiveFocusChanged: if (activeFocus) scroll.reveal(this)
                                }
                            }
                        }
                    }
                }
            }
            Shortcut {
                sequence: "Escape"; enabled: root.inAttempt && !root.startingSession
                onActivated: root.cancel()
            }
        }
    }
}
