import QtQuick
import ".."

// The native PipeWire mixer does not depend on either CLI helper.
StatusMessage {
    required property bool hasEndpoints
    visible: !hasEndpoints
    compact: true
    centered: false
    title: I18n.t("В этой сессии PipeWire не видит аудиоустройств", "No audio devices reported by PipeWire in this session")
    hint: !Dependencies.ready ? "" : (Dependencies.has("wpctl")
        ? I18n.t("Проверьте wpctl status в терминале этой сессии. Вложенная сессия может не иметь доступа к звуку основной.", "Check wpctl status in a terminal in this session. A nested session may not share the host audio.")
        : I18n.t("Проверьте службы звука пользователя (systemctl --user status pipewire wireplumber). Для диагностики через wpctl в Arch нужен wireplumber.", "Check your audio services (systemctl --user status pipewire wireplumber). For the optional wpctl diagnostic, Arch provides wireplumber."))
}
