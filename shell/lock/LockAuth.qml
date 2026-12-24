import QtQuick
import Quickshell.Services.Pam
import ".."

// Credential handling is separate from the compositor lock. Only a successful
// PAM result may emit authenticated; the real lock surface has no fallback.
QtObject {
    id: root

    property string configDirectory: "/etc/pam.d"
    readonly property bool authenticating: _busy || pam.active
    property string errorText: ""
    property bool _busy: false
    property bool _responded: false
    property bool _rejected: false
    property string _pending: ""
    signal authenticated()

    function submit(password) {
        if (authenticating || password.length === 0) return
        errorText = ""
        _pending = password
        _responded = false
        _rejected = false
        _busy = true
        if (!pam.start()) {
            _pending = ""
            _busy = false
            errorText = I18n.t("Не удалось запустить PAM. Проверьте конфигурацию quickshell.", "Could not start PAM. Check the quickshell configuration.")
        }
    }

    readonly property PamContext pam: PamContext {
        config: "quickshell"
        configDirectory: root.configDirectory
        // Unset user lets Quickshell resolve the actual process user rather than
        // a translated placeholder or a stale USER environment variable.
        onPamMessage: {
            if (!responseRequired) return
            if (!responseVisible && !root._responded && root._pending !== "") {
                const response = root._pending
                root._pending = ""
                root._responded = true
                respond(response)
            } else {
                // Never send a password to an echoing prompt or silently hang
                // forever awaiting a second challenge the password-only UI
                // cannot answer. Abort without unlocking and allow a retry.
                root._rejected = true
                root._pending = ""
                root.errorText = I18n.t("PAM требует дополнительный ввод. Проверьте конфигурацию quickshell.", "PAM requires an additional prompt. Check the quickshell configuration.")
                abort()
                root._busy = false
            }
        }
        onError: function(error) {
            root._pending = ""
            if (!root._rejected)
                root.errorText = I18n.t("Сбой проверки PAM. Проверьте конфигурацию quickshell.", "PAM authentication error. Check the quickshell configuration.")
        }
        onCompleted: function(result) {
            root._pending = ""
            root._busy = false
            if (root._rejected) return
            if (result === PamResult.Success) {
                root.errorText = ""
                root.authenticated()
            } else if (result === PamResult.MaxTries) {
                root.errorText = I18n.t("Слишком много попыток входа", "Too many sign-in attempts")
            } else if (result === PamResult.Failed && root._responded) {
                root.errorText = I18n.t("Пароль отклонён политикой PAM", "Password rejected by PAM policy")
            } else {
                root.errorText = I18n.t("Не удалось проверить пароль. Проверьте конфигурацию PAM.", "Could not verify the password. Check the PAM configuration.")
            }
        }
    }
}
