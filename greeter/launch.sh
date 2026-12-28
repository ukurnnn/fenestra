#!/usr/bin/env bash
set -euo pipefail

export XDG_SESSION_TYPE=wayland
export QT_QPA_PLATFORM=wayland
export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
export EGL_PLATFORM=gbm
export RUST_LOG=error

# Greetd создаёт сокет вида /run/greetd-<pid>.sock (с pid-суффиксом).
# Quickshell Greetd ищет путь в $GREETD_SOCK, иначе /run/greetd.sock.
# Если стандартного нет — подставляем фактический сокет демона.
if [ -z "${GREETD_SOCK:-}" ]; then
    for s in /run/greetd.sock /run/greetd-*.sock; do
        if [ -S "$s" ]; then
            export GREETD_SOCK="$s"
            break
        fi
    done
fi

# The compositor hosting this login screen is independent of the chosen login
# session. Keep Niri on existing installations; Hyprland-only machines need no Niri.
host=${GREETER_COMPOSITOR:-auto}
case "$host" in
    auto)
        if command -v niri >/dev/null; then host=niri
        elif command -v Hyprland >/dev/null; then host=hyprland
        else echo "Greeter requires Niri or Hyprland." >&2; exit 1; fi ;;
    niri|hyprland) ;;
    *) echo "GREETER_COMPOSITOR must be auto, niri or hyprland." >&2; exit 2 ;;
esac
export GREETER_COMPOSITOR="$host"
for cmd in qs python3; do
    command -v "$cmd" >/dev/null || { echo "Missing greeter dependency: $cmd" >&2; exit 1; }
done
# Only read an explicitly authorized data snapshot. Never source user configs.
# Explicit administrator overrides take precedence over desktop suggestions.
display_config() {
    [[ -d /var/lib/fenestra-greeter-displays/shared ]] || return 0
    local helper="${BASH_SOURCE[0]%/*}/palette.py" rules
    if rules=$(python3 -I -B -S "$helper" outputs "$host"); then
        printf '%s\n' "$rules"
    fi
}
if [[ "$host" == hyprland ]]; then
    for cmd in Hyprland hyprctl; do
        command -v "$cmd" >/dev/null || { echo "Missing greeter host: $cmd" >&2; exit 1; }
    done
    # Hyprland >= 0.55 uses Lua. Read layout values as data (not Lua source).
    # No user config or user-session integration runs in the isolated greetd seat.
    TEMP_CONFIG="$(mktemp --suffix=.lua)"
    trap 'rm -f -- "$TEMP_CONFIG"' EXIT
    cat > "$TEMP_CONFIG" <<'HYPR_EOF'
hl.config({
    input = { kb_layout = os.getenv("GREETER_KB_LAYOUT") or "us",
              kb_options = os.getenv("GREETER_KB_OPTIONS") or "" },
    animations = { enabled = false },
    xwayland = { enabled = false },
    misc = { disable_hyprland_logo = true, disable_splash_rendering = true }
})
hl.on("hyprland.start", function()
    hl.exec_cmd([[sh -c 'qs -p /etc/xdg/quickshell/greeter/shell.qml; hyprctl dispatch "hl.dsp.exit()"']])
end)
HYPR_EOF
    display_config >> "$TEMP_CONFIG"
    export HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_NO_SD_TARGET=1
    if command -v start-hyprland >/dev/null; then start-hyprland -- -c "$TEMP_CONFIG"
    else Hyprland -c "$TEMP_CONFIG"; fi
    exit
fi
command -v niri >/dev/null || { echo "Missing greeter host: niri" >&2; exit 1; }
export NIRI_LOG=error
TEMP_CONFIG="$(mktemp --suffix=.kdl)"
trap 'rm -f -- "$TEMP_CONFIG"' EXIT

# Optional greeter environment overrides:
#   GREETER_KB_LAYOUT    - xkb layout (e.g. "us,ru")
#   GREETER_KB_OPTIONS   - xkb options (e.g. "grp:alt_shift_toggle")
#   GREETER_NIRI_OUTPUT  - full Niri output block body, e.g. 'mode "1920x1080@60"; scale 1'
#   GREETER_NIRI_OUTPUT_NAME - output name for GREETER_NIRI_OUTPUT (default: "DP-1" if body set)
#   GREETER_NIRI_EXTRA_CONFIG - path to file with extra Niri KDL config appended
keyboard_block=""
if [ -n "${GREETER_KB_LAYOUT:-}" ] || [ -n "${GREETER_KB_OPTIONS:-}" ]; then
    keyboard_block="    keyboard {\n        xkb {\n"
    if [ -n "${GREETER_KB_LAYOUT:-}" ]; then
        keyboard_block+="            layout \"${GREETER_KB_LAYOUT}\"\n"
    fi
    if [ -n "${GREETER_KB_OPTIONS:-}" ]; then
        keyboard_block+="            options \"${GREETER_KB_OPTIONS}\"\n"
    fi
    keyboard_block+="        }\n    }\n"
fi

output_block=""
if [ -n "${GREETER_NIRI_OUTPUT:-}" ]; then
    output_name="${GREETER_NIRI_OUTPUT_NAME:-DP-1}"
    output_block="output \"${output_name}\" {\n    ${GREETER_NIRI_OUTPUT}\n}\n"
fi

extra_config=""
if [ -n "${GREETER_NIRI_EXTRA_CONFIG:-}" ] && [ -f "${GREETER_NIRI_EXTRA_CONFIG}" ]; then
    extra_config="$(cat -- "${GREETER_NIRI_EXTRA_CONFIG}")"
fi

{
    cat <<'NIRI_EOF'
hotkey-overlay {
    skip-at-startup
}

layout {
    background-color "#000000"
}

input {
NIRI_EOF
    if [ -n "$keyboard_block" ]; then
        printf '%b' "$keyboard_block"
    fi
    cat <<'NIRI_EOF'
    mouse {
        accel-profile "flat"
    }
}

NIRI_EOF
    if [[ -z "$output_block" && -z "$extra_config" ]]; then
        display_config
    fi
    if [ -n "$output_block" ]; then
        printf '%b\n' "$output_block"
    fi
    if [ -n "$extra_config" ]; then
        printf '%s\n' "$extra_config"
    fi
    cat <<'NIRI_EOF'
// Лог quickshell пишем в каталог greeter — по нему видно, почему не стартует UI.
// После выхода qs гасим niri: greetd запустит сессию юзера только когда
// завершится процесс гритера (launch.sh → niri → qs), см. greetd-ipc(7).
spawn-at-startup "sh" "-c" "mkdir -p /var/lib/greeter && qs -p /etc/xdg/quickshell/greeter/shell.qml >>/var/lib/greeter/quickshell.log 2>&1; niri msg action quit --skip-confirmation"
NIRI_EOF
} >"$TEMP_CONFIG"

niri -c "$TEMP_CONFIG"
