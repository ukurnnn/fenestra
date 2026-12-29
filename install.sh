#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
CONFIG_NAME="quickshell"
DEFAULT_TARGET="${XDG_CONFIG_HOME:-$HOME/.config}/$CONFIG_NAME"
TARGET_DIR="$DEFAULT_TARGET"

# Options
DO_DEPS=0
DO_APPS=0
DO_LINK=0
DO_COPY=0
DO_GREETER=0
ASSUME_YES=0
DRY_RUN=0
NO_AUR=0
AUR_HELPER=""
PRINT_DEPS=0
CHECK_ONLY=0
DO_UPDATE=0
SNAPSHOT=""
MODULES=""
BACKEND=""
KEYS=0
INTEGRATION=0
VERIFY=0
ALLOW_GREETER=0
ALLOW_KEYS=0
ALLOW_INTEGRATION=0
TOOLS="$SCRIPT_DIR/shell/tools"
ORIGINAL_ARGS=("$@")
PLAIN=0
if [[ "${NO_COLOR+x}" || "${TERM:-dumb}" == dumb ]]; then PLAIN=1; fi

# Colors
if [[ -t 1 && "$PLAIN" -eq 0 ]]; then
  BOLD=$'\033[1m'; DIM=$'\033[2m'; RED=$'\033[31m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; BLUE=$'\033[34m'; RESET=$'\033[0m'
else
  BOLD=""; DIM=""; RED=""; GREEN=""; YELLOW=""; BLUE=""; RESET=""
fi

plain_output() { BOLD=""; DIM=""; RED=""; GREEN=""; YELLOW=""; BLUE=""; RESET=""; }
info()  { printf '%s  [i]%s %s\n' "$BLUE" "$RESET" "$*"; }
ok()    { printf '%s  [+]%s %s\n' "$GREEN" "$RESET" "$*"; }
warn()  { printf '%s  [!]%s %s\n' "$YELLOW" "$RESET" "$*" >&2; }
error() { printf '%s  [x]%s %s\n' "$RED" "$RESET" "$*" >&2; }
die()   { error "$*"; exit 1; }

banner() {
  printf '\n'
  local width="${COLUMNS:-80}" _rows actual
  if [[ -t 0 ]] && read -r _rows actual < <(stty size 2>/dev/null) && [[ "$actual" =~ ^[0-9]+$ && "$actual" -gt 0 ]]; then width="$actual"; fi
  if [[ -t 1 && "$PLAIN" -eq 0 && "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" =~ [Uu][Tt][Ff]-?8 && "$width" -ge 60 ]]; then
    printf '%s╭──────────────────────────────────────────────────────────╮%s\n' "$BLUE" "$RESET"
    printf '%s│%s  ▰ F E N E S T R A   %s/  QUICKSHELL SETUP%s                 %s│%s\n' "$BLUE" "$RESET" "$DIM" "$RESET" "$BLUE" "$RESET"
    printf '%s│%s  Wayland  ·  Glass  ·  Material UI  ·  Classic           %s│%s\n' "$BLUE" "$RESET" "$BLUE" "$RESET"
    printf '%s╰──────────────────────────────────────────────────────────╯%s\n' "$BLUE" "$RESET"
  else
    printf '%sFENESTRA / QUICKSHELL SETUP%s\n' "$BOLD" "$RESET"
    printf '%sWayland | Glass | Material UI | Classic%s\n' "$DIM" "$RESET"
  fi
  printf '  Source  %s\n  Target  %s\n\n' "$SCRIPT_DIR/shell" "$TARGET_DIR"
}

section() { printf '\n%s  [%s] %s%s\n' "$BOLD" "$1" "$2" "$RESET"; }

usage() {
  cat <<'EOF'
Fenestra / Quickshell setup

Usage:
  ./install.sh [options]

Options:
  -h, --help            Show this help
  -d, --deps            Install shell dependencies
      --apps            Optional starter apps for missing roles (terminal, files, images)
  -l, --link            Symlink this repo to the target config dir
  -c, --copy            Copy this repo to the target config dir
  -g, --greeter         Install or upgrade a verified Fenestra greeter (sudo)
  -a, --all             Install deps and link config (legacy shortcut)
  -y, --yes             Skip Fenestra prompts; package-manager confirmations stay on
  -n, --dry-run         Show actions without making changes
      --no-aur          Do not use an AUR helper (Arch)
      --aur-helper CMD  Use a specific AUR helper (yay/paru)
      --target DIR      Install/link target (default: ~/.config/quickshell)
      --print-deps      Print dependency groups and exit
      --check           Read-only feature availability check (no installs)
      --update          Atomic copied-config update; keep settings and recovery copy
      --rollback NAME   Exchange a recovery snapshot with the default installation
      --verify-launch   Start qs and test IPC after install/update/rollback (opt-in)
      --modules LIST    Comma-separated base,pipewire,bluetooth,network,wallpaper,matugen,apps,greeter
      --keybinds        Generate a separate shortcuts file for manual review
      --integration     Generate a separate compositor startup file for manual review
      --compositor NAME Choose niri or hyprland for snippets when detection is ambiguous
      --confirm-greeter | --confirm-keybinds | --confirm-integration
                        Individual consent for batch use. --yes alone never grants these.
      --plain           Disable color and Unicode box drawing

Examples:
  ./install.sh --all
  ./install.sh --deps --link
  ./install.sh --apps --dry-run
  ./install.sh --deps --yes --aur-helper yay
  ./install.sh --greeter
  ./install.sh --check
  ./install.sh --update  # stop the running shell first

Notes:
  - Dependency auto-install currently supports Arch Linux (pacman, optional AUR helper).
    On other distros, use --print-deps and install equivalents manually.
  - Use your existing Niri or Hyprland session. --deps never installs or switches compositors.
  - Clone the repo to a neutral directory, then use --link/--copy to install into the target config directory.
  - --greeter writes the greeter and a Polkit rule under /etc. No services are switched.
  - --target changes the QML location only; settings still use XDG_CONFIG_HOME/quickshell.
  - For upgrades use --update (default target), not --copy, to retain existing settings.
EOF
}

# Resolve packages once. Review and execution use the same argv, never eval.
COMMANDS=()
NOTES=()
schedule() {
  local name="package_command_${#COMMANDS[@]}"
  declare -ga "$name"
  local -n queued_argv="$name"
  queued_argv=("$@")
  COMMANDS+=("$name")
}

confirm() {
  local prompt="$1"
  if [[ "$ASSUME_YES" -eq 1 ]]; then
    info "$prompt [auto-yes]"
    return 0
  fi
  local reply
  read -r -p "$prompt [y/N] " reply || true
  [[ "$reply" =~ ^[Yy]([Ee][Ss])?$ ]]
}

# Dependency groups (Arch package names; alternatives separated by '|')
# Core runtime / shell / utilities
DEPS_CORE=(
  "quickshell|quickshell-git"
  qt6-base qt6-declarative qt6-wayland qt6-svg
  bash coreutils grep gawk sed findutils procps-ng iproute2 util-linux
  git python
)
# Audio / media
DEPS_AUDIO=(
  pipewire pipewire-audio pipewire-pulse "wireplumber|pipewire-media-session"
  libpulse
  cava
)
# Network
DEPS_NETWORK=(
  networkmanager
)
DEPS_BLUETOOTH=(bluez bluez-utils)
DEPS_WALLPAPER=("awww|swww")
# Clipboard
DEPS_CLIPBOARD=(
  wl-clipboard
  cliphist
)
# Screenshots / screen recording
DEPS_SCREENSHOT=(
  grim slurp
  "wf-recorder|wl-screenrec" ffmpeg xdg-utils
)
# Theming / wallpaper integration
DEPS_THEMING=(
  "matugen|matugen-bin"
)
# System login greeter only; the session lock uses PAM, not greetd.
DEPS_GREETER=(
  greetd
)
# Fonts / icons
DEPS_FONTS=(
  "ttf-jetbrains-mono-nerd|nerd-fonts-jetbrains-mono"
  noto-fonts-emoji
)
# Optional tools used by best-effort features
DEPS_OPTIONAL=(
  curl upower headsetcontrol nm-connection-editor polkit
  brightnessctl ddcutil lm_sensors power-profiles-daemon
  pacman-contrib fd python-pillow python-gobject pciutils
)

# The app bundle is opt-in. Prefer existing apps (including Flatpak MIME
# handlers); never launch an app, choose a default, or modify MIME associations.
STARTER_APPS=(kitty thunar swayimg)
# Direct launchers accepted by UpdatesService.qml, including the desktop selector.
UPGRADE_TERMINALS='xdg-terminal-exec|kitty|foot|alacritty|konsole|xterm'
upgrade_launcher_present() {
  local choice choices=()
  IFS='|' read -r -a choices <<<"$UPGRADE_TERMINALS"
  for choice in "${choices[@]}"; do command -v -- "$choice" >/dev/null 2>&1 && return 0; done
  return 1
}
starter_role_present() {
  local role="$1" mime="" cmd handler
  local candidates=()
  case "$role" in
    kitty)
      # Direct fallbacks used by the package updater, plus common desktop terminals.
      candidates=(kitty foot alacritty konsole xterm ghostty wezterm kgx gnome-terminal xfce4-terminal ptyxis cosmic-term)
      if [[ -n "${TERMINAL:-}" ]] && command -v -- "$TERMINAL" >/dev/null 2>&1; then return 0; fi ;;
    thunar) candidates=(thunar nautilus dolphin nemo pcmanfm pcmanfm-qt caja); mime=inode/directory ;;
    swayimg) candidates=(imv-wayland loupe eog eom gwenview ristretto feh swayimg qview); mime=image/png ;;
    *) return 1 ;;
  esac
  for cmd in "${candidates[@]}"; do command -v "$cmd" >/dev/null 2>&1 && return 0; done
  if [[ -n "$mime" ]] && command -v xdg-mime >/dev/null 2>&1; then
    handler=$(xdg-mime query default "$mime" 2>/dev/null) || handler=""
    [[ -n "$handler" && "$handler" == *.desktop ]] && return 0
  fi
  return 1
}

print_deps() {
  local group
  for group in CORE AUDIO NETWORK BLUETOOTH CLIPBOARD SCREENSHOT THEMING FONTS OPTIONAL GREETER; do
    local -n packages="DEPS_$group"
    printf '\n[%s] %s\n' "$group" "${packages[*]}"
  done
  printf '\n[STARTER APPS / --apps only] %s\n' "${STARTER_APPS[*]}"
  cat <<'EOF'

[SESSION] Use your own Niri (niri) or Hyprland (hyprland) session.
Neither compositor is installed or reconfigured by --deps.
Alternatives are separated by |. GREETER is separate (--greeter); no login manager is enabled automatically.
Python 3.10+ and Qt/Quickshell are needed for profiles, Studio, extensions and maintenance.
Recording is silent; ffmpeg provides video previews and ffprobe validation.
Matugen reads the existing awww/swww daemon or the selected wallpaper from Waypaper config.ini.
Wallpaper picker: optional awww|swww (manual setup; --modules wallpaper installs the package only).
--deps does not install a wallpaper manager or MPRIS CLI. Native media controls use D-Bus.
The session lock requires a usable quickshell PAM service; greetd is only for the separate login screen.
Bluetooth uses bluez (daemon) AND bluez-utils (bluetoothctl); the installer does not start the service or power on devices.
Native sound controls need PipeWire audio nodes, not a particular external mixer. Existing PulseAudio is not replaced. Fresh Arch audio packages may enable their own user sockets.
--apps adds kitty (terminal), thunar (files), swayimg (images) only for missing roles.
For other installed terminals, --apps supplies xdg-terminal-exec for the Pacman action; no defaults are changed.
Optional: Bluetooth service, brightness/DDC hardware, active PipeWire/WirePlumber,
checkupdates (pacman-contrib), clipboard watcher and a Nerd Font. Distro package names vary.
EOF
}

check_feature() {
  local label="$1" level="$2"; shift 2
  local requirement choice found missing=() choices=()
  for requirement in "$@"; do
    found=0
    IFS='|' read -r -a choices <<<"$requirement"
    for choice in "${choices[@]}"; do
      if command -v "$choice" >/dev/null 2>&1; then found=1; break; fi
    done
    [[ "$found" -eq 1 ]] || missing+=("$requirement")
  done
  if [[ ${#missing[@]} -eq 0 ]]; then ok "$label"; else
    warn "$label: missing ${missing[*]}"
    [[ "$level" == optional ]] || CHECK_FAILED=1
  fi
}

check_features() {
  CHECK_FAILED=0
  section 01 'Runtime / required'
  # Short form is also invoked by lock, update, reload and compositor bindings.
  check_feature 'Quickshell runtime and IPC' required qs
  if ! command -v qs >/dev/null 2>&1 && command -v quickshell >/dev/null 2>&1; then
    warn 'Only the long quickshell command is on PATH; Fenestra needs the qs executable for its IPC actions.'
  fi
  check_feature 'Profiles, Studio, extensions, updates' required python3 git
  local session
  if command -v python3 >/dev/null 2>&1; then
    if ! python3 -B -c 'import sys; sys.exit(sys.version_info < (3, 10))'; then
      warn 'Python 3.10+ required'; CHECK_FAILED=1
    elif ! session="$(python3 -B "$SCRIPT_DIR/shell/tools/maintenance.py" compositor)"; then
      error 'Cannot read the Fenestra session selector; check the source tree'; CHECK_FAILED=1
    else
      case "$session" in
        niri) check_feature 'Niri session (CLI for desktop actions)' required niri ;;
        hyprland) info 'Hyprland session selected (native IPC; connection not tested)' ;;
        *) warn 'No unambiguous supported session detected. Desktop actions need a Niri or Hyprland session.' ;;
      esac
    fi
  fi
  if [[ "${1:-}" == core ]]; then return "$CHECK_FAILED"; fi
  section 02 'Feature availability (local checks only; not active services)'
  check_feature 'Native sound backend (not a device check)' optional pipewire
  check_feature 'Sound diagnostics' optional wpctl
  check_feature 'Pulse-compatible headset metadata' optional pactl
  check_feature 'Audio visualizer' optional cava
  check_feature 'Network' optional nmcli
  check_feature 'Bluetooth client (Arch: bluez-utils)' optional bluetoothctl
  if command -v bluetoothd >/dev/null 2>&1 || [[ -x /usr/lib/bluetooth/bluetoothd || -x /usr/libexec/bluetooth/bluetoothd || -x /usr/libexec/bluetoothd ]]; then
    ok 'BlueZ daemon (service state not checked)'
  else
    warn 'Bluetooth daemon not found in standard paths (Arch: bluez, separate from bluez-utils)'
  fi
  if ! command -v busctl >/dev/null 2>&1 && ! python3 -B -c 'from gi.repository import Gio' 2>/dev/null; then
    warn 'Bluetooth status needs busctl or Python GIO (Arch: python-gobject).'
  fi
  check_feature 'Clipboard history' optional wl-copy wl-paste cliphist
  check_feature 'Screenshots' optional grim slurp
  check_feature 'Video recording' optional 'wf-recorder|wl-screenrec'
  check_feature 'Video previews / open files' optional ffmpeg ffprobe xdg-open
  check_feature 'Wallpaper palette' optional matugen
  check_feature 'Wallpaper picker / live query (client only)' optional 'awww|swww'
  # The palette backend opens this file directly. Its existence says nothing
  # about the configured image; never parse or print private paths here.
  local wp_config="${XDG_CONFIG_HOME:-$HOME/.config}/waypaper/config.ini"
  if [[ -f "$wp_config" && -r "$wp_config" ]]; then ok 'Waypaper fallback: config.ini is readable (selection not tested)'
  else info 'No readable Waypaper config.ini; not needed with a live wallpaper backend or a fixed palette.'; fi
  check_feature 'Weather requests' optional curl
  check_feature 'Display brightness / DDC' optional 'brightnessctl|light|ddcutil'
  check_feature 'System sensors' optional sensors
  check_feature 'GPU information (Arch: pciutils)' optional lspci
  check_feature 'Advanced connection editor' optional nm-connection-editor
  check_feature 'System actions' optional systemctl
  if command -v pacman >/dev/null 2>&1; then
    check_feature 'Pacman full-upgrade commands (terminal selection not tested)' optional sudo "$UPGRADE_TERMINALS"
  else info 'Pacman full-upgrade action is Arch-specific.'; fi
  check_feature 'Power profiles' optional powerprofilesctl
  check_feature 'Fresh Pacman updates' optional checkupdates
  check_feature 'Fast file search' optional fd
  if command -v python3 >/dev/null 2>&1 && python3 -B -c 'import PIL' 2>/dev/null; then ok "Image previews / album-art colors"; else warn "Image previews / album-art colors: missing Python Pillow"; fi
  check_feature 'Headset battery' optional 'headsetcontrol|upower'
  local pam_state
  if pam_state=$(python3 -B "$SCRIPT_DIR/shell/tools/lock_pam.py" 2>/dev/null); then
    ok 'Session lock: quickshell PAM syntax looks plausible (authentication NOT tested)'
  else
    case "$pam_state" in
      missing) warn 'Session lock: quickshell PAM service not found; configure it before locking.' ;;
      invalid) warn 'Session lock: malformed quickshell PAM service; repair it before locking (see docs/CONFIGURATION.md).' ;;
      *) warn 'Session lock: could not read or check quickshell PAM service; verify it before locking.' ;;
    esac
  fi
  info 'Optional desktop apps (terminal, files, images): preview with --apps --dry-run.'
  if [[ "$CHECK_FAILED" -eq 0 ]]; then ok 'Core command checks passed'; else error 'Core runtime incomplete'; fi
  return "$CHECK_FAILED"
}

# Parse args
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    -d|--deps) DO_DEPS=1; shift ;;
    --apps) DO_APPS=1; shift ;;
    -l|--link) DO_LINK=1; shift ;;
    -c|--copy) DO_COPY=1; shift ;;
    -g|--greeter) DO_GREETER=1; shift ;;
    -a|--all) DO_DEPS=1; DO_LINK=1; shift ;;
    -y|--yes) ASSUME_YES=1; shift ;;
    -n|--dry-run) DRY_RUN=1; shift ;;
    --no-aur) NO_AUR=1; shift ;;
    --aur-helper) [[ $# -ge 2 && "$2" != -* ]] || die "--aur-helper needs a command"; AUR_HELPER="$2"; shift 2 ;;
    --target) [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || die "--target needs a path"; TARGET_DIR="$2"; shift 2 ;;
    --check) CHECK_ONLY=1; shift ;;
    --update) DO_UPDATE=1; shift ;;
    --rollback) [[ $# -ge 2 && "$2" =~ ^fenestra-recovery-[A-Za-z0-9_-]+$ ]] || die 'Expected a recovery directory name'; SNAPSHOT="$2"; shift 2 ;;
    --modules) [[ $# -ge 2 && "$2" =~ ^[a-z]+(,[a-z]+)*$ ]] || die '--modules needs a comma-separated list'; MODULES="$2"; shift 2 ;;
    --compositor) [[ $# -ge 2 && "$2" =~ ^(niri|hyprland)$ ]] || die 'Expected niri or hyprland'; BACKEND="$2"; shift 2 ;;
    --verify-launch) VERIFY=1; shift ;;
    --keybinds) KEYS=1; shift ;;
    --integration) INTEGRATION=1; shift ;;
    --confirm-greeter) ALLOW_GREETER=1; shift ;;
    --confirm-keybinds) ALLOW_KEYS=1; shift ;;
    --confirm-integration) ALLOW_INTEGRATION=1; shift ;;
    --plain) PLAIN=1; plain_output; shift ;;
    --print-deps) PRINT_DEPS=1; shift ;;
    *) die "Unknown option: $1 (use --help)" ;;
  esac
done

if [[ "$PRINT_DEPS" -eq 1 ]]; then
  print_deps
  exit 0
fi

ACTION_COUNT=$((DO_LINK + DO_COPY + DO_UPDATE))
if [[ -n "$SNAPSHOT" ]]; then ((++ACTION_COUNT)); fi
if (( ACTION_COUNT > 1 )); then
  die "Choose only one of --link, --copy, --update, --rollback"
fi
if [[ "$CHECK_ONLY" -eq 1 ]]; then
  banner; check_features; exit $?
fi

GROUPS_SELECTED=()
if (( DO_DEPS )); then
  GROUPS_SELECTED=(CORE AUDIO NETWORK BLUETOOTH CLIPBOARD SCREENSHOT THEMING FONTS OPTIONAL)
fi
IFS=, read -ra choices <<< "$MODULES"
for choice in "${choices[@]}"; do
  case "$choice" in
    base) GROUPS_SELECTED+=(CORE FONTS) ;;
    pipewire) GROUPS_SELECTED+=(AUDIO) ;;
    bluetooth) GROUPS_SELECTED+=(BLUETOOTH) ;;
    network) GROUPS_SELECTED+=(NETWORK) ;;
    wallpaper) GROUPS_SELECTED+=(WALLPAPER) ;;
    matugen) GROUPS_SELECTED+=(THEMING) ;;
    apps) DO_APPS=1 ;;
    greeter) DO_GREETER=1; GROUPS_SELECTED+=(GREETER) ;;
    *) die "Unknown module: $choice" ;;
  esac
done
if [[ ${#GROUPS_SELECTED[@]} -gt 0 ]]; then DO_DEPS=1; fi
if (( VERIFY && ! (DO_COPY + DO_LINK + DO_UPDATE) )) && [[ -z "$SNAPSHOT" ]]; then die '--verify-launch needs an installation action'; fi
if [[ $((DO_DEPS + DO_LINK + DO_COPY + DO_GREETER + DO_UPDATE + DO_APPS + KEYS + INTEGRATION)) -eq 0 && -z "$SNAPSHOT" ]]; then
  [[ -t 0 && "$ASSUME_YES" -eq 0 ]] || die "Select an explicit action (see --help)"
  if [[ -t 1 && "$PLAIN" -eq 0 && "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" =~ [Uu][Tt][Ff]-?8 && ${COLUMNS:-80} =~ ^[0-9]+$ && ${COLUMNS:-80} -ge 60 ]]; then
    exec python3 -B "$TOOLS/installer_tui.py" "${ORIGINAL_ARGS[@]}"
  fi
  plain_output
  PLAIN=1
  banner
  section 00 'Choose installation mode'
  printf '%s\n' '  [1] Install dependencies + copy (recommended for local config)'     '  [2] Install dependencies + link (developer checkout)'     '  [3] Update existing copy, preserve settings (stop Quickshell first)'     '  [4] Check system only' '  [5] Greeter (system-wide; separate confirmation)' '  [6] Optional desktop apps: terminal, file manager, image viewer' '  [0] Exit without changes'
  read -r -p '  Select [0]: ' selection || selection=0
  case "$selection" in
    1|2) DO_DEPS=1; GROUPS_SELECTED=(CORE FONTS); if [[ "$selection" == 1 ]]; then DO_COPY=1; else DO_LINK=1; fi ;;
    3) DO_UPDATE=1;; 4) check_features; exit $?;; 5) DO_GREETER=1;; 6) DO_APPS=1;;
    0|'') exit 0;; *) die 'Invalid selection';;
  esac
  ACTION_COUNT=$((DO_COPY + DO_LINK + DO_UPDATE))
fi

detect_aur_helper() {
  if [[ -n "$AUR_HELPER" ]]; then
    command -v "$AUR_HELPER" >/dev/null 2>&1 && { echo "$AUR_HELPER"; return 0; }
    warn "Requested AUR helper '$AUR_HELPER' not found"
    return 1
  fi
  for h in yay paru; do
    if command -v "$h" >/dev/null 2>&1; then echo "$h"; return 0; fi
  done
  return 1
}

pacman_install() {
  local pkgs=("$@")
  [[ ${#pkgs[@]} -eq 0 ]] && return 0
  local transaction
  transaction="$(pacman -Sp --needed --print-format '%n %v' "${pkgs[@]}" </dev/null)" ||
    die 'Cannot preview the repository transaction. Check package conflicts and repository metadata.'
  if [[ -n "$transaction" ]]; then NOTES+=("Transaction including dependencies:" "$transaction"); fi
  if [[ "$DRY_RUN" -eq 0 ]] && ! command -v sudo >/dev/null 2>&1; then
    error "Package installation needs sudo. Install the listed packages as an administrator, then run --check and --copy/--link as your desktop user."
    return 1
  fi
  local cmd=(sudo pacman -S --needed)
  # --yes covers Fenestra prompts, not package replacements or conflict resolution.
  cmd+=("${pkgs[@]}")
  schedule "${cmd[@]}"
}

aur_install() {
  local helper="$1"; shift
  local pkgs=("$@")
  [[ ${#pkgs[@]} -eq 0 ]] && return 0
  local cmd=("$helper" -S --needed)
  # --yes covers Fenestra prompts, not package replacements or conflict resolution.
  cmd+=("${pkgs[@]}")
  schedule "${cmd[@]}"
}

resolve_group_arch() {
  # Echo packages to install: prefer ones available in repos; for alternatives pick first available.
  local out=()
  local item
  for item in "$@"; do
    if [[ "$item" == *"|"* ]]; then
      IFS='|' read -r -a alts <<<"$item"
      local chosen=""
      local a
      for a in "${alts[@]}"; do
        if pacman -T "$a" >/dev/null 2>&1; then chosen="$a"; break; fi
      done
      if [[ -z "$chosen" ]]; then
        for a in "${alts[@]}"; do
          if pacman -Si "$a" >/dev/null 2>&1; then chosen="$a"; break; fi
        done
      fi
      [[ -z "$chosen" ]] && chosen="${alts[0]}"
      out+=("$chosen")
    else
      out+=("$item")
    fi
  done
  printf '%s\n' "${out[@]}" | awk '!seen[$0]++'
}

split_repo_aur_arch() {
  local -n _repo="$1"; local -n _aur="$2"; shift 2
  _repo=(); _aur=()
  local p
  for p in "$@"; do
    if pacman -Si "$p" >/dev/null 2>&1; then
      _repo+=("$p")
    else
      _aur+=("$p")
    fi
  done
}

install_deps_arch() {
  NOTES+=("Arch: only missing packages. Check the package manager's transaction before authorizing.")
  NOTES+=("Package scripts may enable user sockets. No service switching, PAM edits or wallpaper changes.")
  local helper=""
  if [[ "$NO_AUR" -eq 0 ]]; then
    helper="$(detect_aur_helper || true)"
  fi

  local groups=("${GROUPS_SELECTED[@]/#/DEPS_}")
  local all_pkgs=()
  local g p
  for g in "${groups[@]}"; do
    local -n arr="$g"
    local resolved=()
    if [[ "$g" == DEPS_AUDIO ]] && pacman -T pulse-native-provider >/dev/null 2>&1 && ! pacman -T pipewire-pulse >/dev/null 2>&1; then
      NOTES+=('Existing PulseAudio-compatible server kept. Switching audio servers is a separate choice.')
      resolved=(libpulse cava)
    elif [[ "$g" == DEPS_AUDIO ]] && pacman -T pipewire-session-manager >/dev/null 2>&1; then
      # Real package names are not exhaustive (e.g. custom policy managers).
      # pipewire-pulse already accepts any provider of this virtual dependency.
      for p in "${arr[@]}"; do [[ "$p" == 'wireplumber|pipewire-media-session' ]] || resolved+=("$p"); done
    else
      mapfile -t resolved < <(resolve_group_arch "${arr[@]}")
    fi
    local present=() missing=()
    for p in "${resolved[@]}"; do
      if pacman -T "$p" >/dev/null 2>&1; then present+=("$p"); else missing+=("$p"); fi
    done
    NOTES+=("${WHY[${g#DEPS_}]} | present: ${present[*]:--} | missing: ${missing[*]:--}")
    all_pkgs+=("${missing[@]}")
  done

  # de-dup
  mapfile -t all_pkgs < <(printf '%s\n' "${all_pkgs[@]}" | awk 'NF && !seen[$0]++')

  local repo_pkgs=() aur_pkgs=()
  split_repo_aur_arch repo_pkgs aur_pkgs "${all_pkgs[@]}"

  # -Si also fails when the sync databases are missing or unreadable. Never
  # hand an entire desktop stack to an AUR helper on that basis. These two
  # dependencies normally exist in Arch's core and extra databases.
  if [[ ${#aur_pkgs[@]} -gt 0 ]] && ! pacman -Si coreutils qt6-base >/dev/null; then
    die 'Pacman could not resolve base packages from its configured repositories. No packages installed. Check your repository configuration and full system update before retrying; not falling back to the AUR.'
  fi

  if [[ ${#repo_pkgs[@]} -gt 0 ]]; then
    NOTES+=("Repository: ${#repo_pkgs[@]} package(s) via sudo pacman")
    pacman_install "${repo_pkgs[@]}" || die "Repository package installation failed; configuration left untouched."
  fi

  if [[ ${#aur_pkgs[@]} -gt 0 ]]; then
    if [[ -n "$helper" && "$NO_AUR" -eq 0 ]]; then
      NOTES+=("AUR: ${#aur_pkgs[@]} package(s) via $helper. Third-party builds may request sudo and resolve extra dependencies.")
      aur_install "$helper" "${aur_pkgs[@]}" || warn "AUR packages incomplete; check availability below."
    else
      NOTES+=("Manual only, no AUR command scheduled: ${aur_pkgs[*]}")
    fi
  fi
}

install_starter_apps() {
  local missing=() pkg
  for pkg in "${STARTER_APPS[@]}"; do
    if starter_role_present "$pkg"; then
      NOTES+=("Existing app for $pkg role kept.")
      if [[ "$pkg" == kitty ]] && command -v pacman >/dev/null 2>&1 && ! upgrade_launcher_present; then
        # Do not install a second terminal or assume an unknown terminal supports -e.
        NOTES+=("Pacman updates can use the existing terminal via xdg-terminal-exec.")
        missing+=(xdg-terminal-exec)
      fi
    else missing+=("$pkg"); fi
  done
  if [[ ${#missing[@]} -eq 0 ]]; then NOTES+=('All starter roles are already covered.'); return 0; fi
  if ! command -v pacman >/dev/null 2>&1; then
    NOTES+=("Install equivalent starter apps manually for these roles: ${missing[*]}"); return 0
  fi
  for pkg in "${missing[@]}"; do
    pacman -Si "$pkg" >/dev/null 2>&1 || die "No repository candidate for $pkg. Check your Arch mirrors and full system update; nothing installed."
  done
  NOTES+=("Starter apps for missing roles only (terminal, files, images): ${missing[*]}")
  pacman_install "${missing[@]}" || die 'Starter app installation failed.'
}

declare -A WHY=(
  [CORE]='Quickshell, Qt and desktop helpers' [AUDIO]='PipeWire mixer, visualizer and headset metadata'
  [FONTS]='Icons and emoji' [NETWORK]='NetworkManager connections' [BLUETOOTH]='BlueZ daemon and device controls'
  [WALLPAPER]='Wallpaper picker backend, manual startup' [THEMING]='Matugen wallpaper palette'
  [CLIPBOARD]='Clipboard history' [SCREENSHOT]='Capture, recording and previews'
  [OPTIONAL]='Hardware, search, updates and image previews' [GREETER]='greetd login manager'
)

install_deps() {
  if command -v pacman >/dev/null 2>&1; then
    install_deps_arch
  else
    NOTES+=('No pacman. Install equivalents manually for the selected features.')
    local group
    for group in "${GROUPS_SELECTED[@]}"; do
      local -n packages="DEPS_$group"
      NOTES+=("${WHY[$group]}: ${packages[*]}")
    done
  fi
}

backup_path() {
  local bak
  bak="$1.bak.$(stat -c '%i-%Z' -- "$1")"
  while [[ -e "$bak" || -L "$bak" ]]; do bak="$bak.1"; done
  echo "$bak"
}

ensure_parent_dir() {
  local dir
  dir="$(dirname -- "$1")"
  [[ -d "$dir" ]] || mkdir -p -- "$dir"
}

target_path() {
  # Resolve the parent but never follow the destination's final symlink.
  local leaf parent dst src home config
  leaf="$(basename -- "$TARGET_DIR")"
  [[ "$leaf" != / && "$leaf" != . && "$leaf" != .. ]] || die "Invalid target: $TARGET_DIR"
  parent="$(realpath -m -- "$(dirname -- "$TARGET_DIR")")"
  dst="$parent/$leaf"
  src="$(realpath -- "$SCRIPT_DIR")"
  home="$(realpath -m -- "$HOME")"
  config="$(realpath -m -- "${XDG_CONFIG_HOME:-$HOME/.config}")"
  if [[ "$dst" == "$home" || "$dst" == "$config" || "$dst" == "$src" || "$src" == "$dst/"* || "$dst" == "$src/"* ]]; then
    die "Choose a target separate from your home/config root and source checkout: $dst"
  fi
  printf '%s\n' "$dst"
}

prepare_replacement() {
  local dst="$1" default
  default="$(realpath -m -- "$(dirname -- "$DEFAULT_TARGET")")/quickshell"
  if [[ -L "$dst" && "$dst" -ef "$SCRIPT_DIR/shell" && "$DO_LINK" -eq 1 ]]; then
    NOTES+=("Already linked to this checkout")
    return
  fi
  if [[ -e "$dst" || -L "$dst" ]]; then
    if [[ "$dst" == "$default" && "$DO_COPY" -eq 1 && -f "$dst/shell.qml" && -f "$dst/BarConfig.qml" ]]; then
      NOTES+=("Existing Fenestra installation: using --update to preserve settings.")
      DO_COPY=0
      DO_UPDATE=1
    elif [[ "$dst" != "$default" && -L "$dst" ]]; then
      BACKUP="$(backup_path "$dst")"
      NOTES+=("Custom target: save link itself at $BACKUP. Linked files stay in place.")
    else
      die "Conflict: $dst is occupied. Inspect it first or choose a separate --target. No files replaced."
    fi
  fi
}

publish_stage() {
  local stage="$1" dst="$2" tmp="$3"
  if [[ -n "$BACKUP" ]]; then
    # Stage at the final backup name, then exchange. Neither entry is ever absent.
    if [[ ! -L "$dst" || "$(backup_path "$dst")" != "$BACKUP" ]]; then
      rm -rf -- "$tmp"; die 'Custom target changed after review'
    fi
    mv -T -n -- "$stage" "$BACKUP"
    if [[ -e "$stage" || -L "$stage" ]]; then rm -rf -- "$tmp"; die "Backup name taken"; fi
    rmdir -- "$tmp"
    mv -T --exchange --no-copy -- "$dst" "$BACKUP" || die "Exchange failed. Both entries retained."
    ok "Backed up to $BACKUP"
  else
    if ! mv -T -n -- "$stage" "$dst" || [[ -e "$stage" || -L "$stage" ]]; then
      rm -rf -- "$tmp"; die "Could not publish configuration without replacing files"
    fi
    rmdir -- "$tmp"
  fi
}

link_config() {
  local src dst tmp
  src="$(cd -- "$SCRIPT_DIR/shell" && pwd -P)"
  dst="$(target_path)" || exit 1
  if [[ -L "$dst" && "$src" -ef "$dst" ]]; then ok "Already linked to this checkout"; return; fi
  ensure_parent_dir "$dst"
  tmp="$(mktemp -d -- "$(dirname -- "$dst")/.fenestra-stage.XXXXXX")"
  if ! ln -s -- "$src" "$tmp/quickshell"; then rmdir -- "$tmp"; die "Could not stage symlink"; fi
  publish_stage "$tmp/quickshell" "$dst" "$tmp"
  ok "Linked $dst -> $src"
}

copy_config() {
  local src dst tmp
  src="$(cd -- "$SCRIPT_DIR/shell" && pwd -P)"
  dst="$(target_path)" || exit 1
  ensure_parent_dir "$dst"
  tmp="$(mktemp -d -- "$(dirname -- "$dst")/.fenestra-stage.XXXXXX")"
  # Reuse the maintenance backend so fresh copies and updates use precisely the
  # same file exclusion/redaction and revision-stamping rules.
  if ! python3 -B -c 'import sys; sys.path.insert(0, sys.argv[1]); from maintenance import stage; from pathlib import Path; stage(Path(sys.argv[2]), expected_release=sys.argv[3])' "$src/tools" "$tmp/quickshell" "$release_sha"; then
    rm -rf -- "$tmp"; die "Could not stage fresh config; original target untouched"
  fi
  publish_stage "$tmp/quickshell" "$dst" "$tmp"
  ok "Copied config to $dst"
}

greeter_prerequisites() {
  command -v greetd >/dev/null 2>&1 || die 'Install greetd first or select --modules greeter.'
  getent passwd greeter >/dev/null && getent group greeter >/dev/null || die 'Existing greeter user and group required.'
}

consent() {
  local label="$1" approved="$2" answer
  if (( approved )); then return; fi
  if (( ASSUME_YES )); then die "Separate consent required: --confirm-$label"; fi
  read -r -p "Authorize $label as shown? [y/N] " answer || answer=""
  [[ "$answer" =~ ^[Yy]([Ee][Ss])?$ ]] || die "Cancelled. No changes made."
}

# Pin the planner and apply code even for a Greeter-only or snippets-only run.
installer_hash() {
  python3 -I -B -S - "$SCRIPT_DIR" "$DO_GREETER" <<'PYTHON'
import hashlib, pathlib, sys
root = pathlib.Path(sys.argv[1])
digest = hashlib.sha256()
for directory in (root / "shell", root / "shell/tools"):
    if directory.is_symlink() or not directory.is_dir():
        sys.exit(f"Unsafe installer directory: {directory}")
paths = [root / "install.sh", *sorted((root / "shell/tools").glob("*.py"))]
if sys.argv[2] == "1":
    paths.extend([root / "greeter/deploy.sh", root / "greeter/deployment.py"])
for path in paths:
    if path.parent.is_symlink() or path.is_symlink() or not path.is_file():
        sys.exit(f"Unsafe installer source: {path}")
    digest.update(str(path.relative_to(root)).encode() + b"\0" + hashlib.sha256(path.read_bytes()).digest())
print(digest.hexdigest())
PYTHON
}

plan_hash() {
  local prefix="$1 SHA256: " line value=""
  while IFS= read -r line; do
    if [[ "$line" == "$prefix"* ]]; then
      [[ -z "$value" ]] || die 'Ambiguous plan digest'
      value="${line#"$prefix"}"
    fi
  done <<< "$report"
  [[ "$value" =~ ^[a-f0-9]{64}$ ]] || die "Missing $1 plan digest"
  printf '%s' "$value"
}

verify_installer() {
  [[ "$(installer_hash)" == "$installer_sha" ]] || die 'Installer changed after review. Preview again.'
}

verify_sources() {
  verify_installer
  [[ "$(target_path)" == "$TARGET_DIR" ]] || die 'Target path changed after review. Preview again.'
  python3 -B "$TOOLS/installer.py" verify "$TARGET_DIR" "${FILE_ARGS[@]}"
  if (( DO_GREETER )); then
    bash "$SCRIPT_DIR/greeter/deploy.sh" --verify --expected-sha "$greeter_sha" >/dev/null || die 'Greeter plan changed. Preview again.'
  fi
}

render_plan() {
  printf 'Fenestra Installer 2.1 | dry-run\n'
  local engine
  engine="$(installer_hash)" || return 1
  echo "Installer SHA256: $engine"
  if (( ${#NOTES[@]} )); then printf '%s\n' "${NOTES[@]}"; fi
  local name arg
  for name in "${COMMANDS[@]}"; do
    local -n preview_argv="$name"
    printf '[dry]'
    for arg in "${preview_argv[@]}"; do printf ' %q' "$arg"; done
    printf '\n'
  done
  if (( DO_GREETER )); then
    echo "Greeter: separate consent, sudo, greetd and greeter user/group required."
    if ! command -v greetd >/dev/null; then echo 'Missing: greetd. Use --modules greeter to request the package.'; fi
    bash "$SCRIPT_DIR/greeter/deploy.sh" --plan || return 1
  fi
  if (( ! DO_GREETER && ! ${#COMMANDS[@]} )); then echo 'Permissions: user only. No package commands or sudo.'; fi
  python3 -B "$TOOLS/installer.py" plan "$TARGET_DIR" "${FILE_ARGS[@]}"
}

post_install_notes() {
  section '>' 'Next steps'
  cat <<EOF
  Start: qs -p "$TARGET_DIR/shell.qml"
  Configure: qs -p "$TARGET_DIR/shell.qml" ipc call controlcenter toggle
  Optional first-run setup (default installation): python3 -B "$TARGET_DIR/tools/first-run.py"
  Existing wallpaper and compositor settings remain untouched. Pick automatic colors in Settings.
  Optional wallpaper picker (needs a running awww/swww daemon to apply):
    qs -p "$TARGET_DIR/shell.qml" ipc call wallpaper toggle
  To replace an existing wallpaper shortcut, see docs/WALLPAPERS.md.
  Optional clipboard history (use one watcher only):
    wl-paste --watch python3 "$TARGET_DIR/tools/clipboard.py" store
  Niri: see docs/CONFIGURATION.md. Hyprland (Lua): see integrations/hyprland/fenestra.lua.
  Recovery: see docs/FENESTRA-2.md.
EOF
}

main() {
  local stage=0 total report name digest action=none installer_sha greeter_sha release_sha
  local -a FILE_ARGS=() maintenance=()
  BACKUP=""
  command -v python3 >/dev/null || die 'Install Python 3.10+ first. No changes made.'
  [[ "$TARGET_DIR" != *[[:cntrl:]]* ]] || die 'Invalid control character in target'
  TARGET_DIR="$(target_path)"
  if (( DO_LINK || DO_COPY )); then prepare_replacement "$TARGET_DIR"; fi
  if (( DO_LINK )); then action="link"; fi
  if (( DO_COPY )); then action=copy; fi
  if (( VERIFY )); then FILE_ARGS+=(--launch); maintenance+=(--verify-launch); fi
  if (( DO_UPDATE )); then
    action=update
    SNAPSHOT="$(python3 -B "$TOOLS/installer.py" slot "$TARGET_DIR")"
    maintenance+=(--expected-snapshot "$SNAPSHOT" update)
  elif [[ -n "$SNAPSHOT" ]]; then
    action=rollback
    maintenance+=(rollback "$SNAPSHOT")
  fi
  FILE_ARGS+=(--action "$action" --snapshot "$SNAPSHOT")
  if [[ -n "$BACKEND" ]]; then FILE_ARGS+=(--backend "$BACKEND"); fi
  if (( KEYS )); then FILE_ARGS+=(--keys); fi
  if (( INTEGRATION )); then FILE_ARGS+=(--integration); fi
  if (( DO_DEPS )); then install_deps; fi
  if (( DO_APPS )); then install_starter_apps; fi
  if [[ "$action" != none ]]; then
    for name in qs git; do
      command -v "$name" >/dev/null || NOTES+=("Missing: $name. Check --modules base before starting.")
    done
  fi

  report="$(render_plan)" || { printf '%s\n' "$report"; die 'Preflight failed. No changes made.'; }
  if [[ -z "${FENESTRA_REVIEW_SHA:-}" || "$DRY_RUN" -eq 1 ]]; then
    printf '%s\n' "$report"
  else
    digest="$(printf '%s\n' "$report" | python3 -B -c 'import sys, hashlib; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest())')"
    [[ "$digest" == "$FENESTRA_REVIEW_SHA" ]] || die "Plan changed after review. Preview again."
  fi
  if (( DRY_RUN )); then return; fi
  installer_sha="$(plan_hash Installer)"
  if (( DO_GREETER )); then greeter_sha="$(plan_hash Greeter)"; fi
  if [[ "$action" != none ]]; then
    release_sha="$(plan_hash Release)"
    FILE_ARGS+=(--expected-release "$release_sha")
    maintenance=(--expected-release "$release_sha" "${maintenance[@]}")
  fi
  if (( KEYS || INTEGRATION )); then
    local snippets_sha
    snippets_sha="$(plan_hash Snippets)"
    FILE_ARGS+=(--expected-snippets "$snippets_sha")
  fi
  if (( DO_GREETER )); then consent greeter "$ALLOW_GREETER"; fi
  if (( KEYS )); then consent keybinds "$ALLOW_KEYS"; fi
  if (( INTEGRATION )); then consent integration "$ALLOW_INTEGRATION"; fi
  if [[ -t 0 || -n "$SNAPSHOT" || -n "$BACKUP" || ${#COMMANDS[@]} -gt 0 ]]; then
    confirm 'Apply reviewed plan (Quickshell stopped for exchange)?' || die 'Cancelled. No changes made.'
  fi

  verify_sources
  total=$((${#COMMANDS[@]} + ACTION_COUNT + DO_GREETER + KEYS + INTEGRATION))
  for name in "${COMMANDS[@]}"; do
    local -n apply_argv="$name"
    section "$((++stage))/$total" "Packages via ${apply_argv[0]}"
    "${apply_argv[@]}" || die 'Package installation failed. Configuration left untouched.'
  done
  if (( ${#COMMANDS[@]} )); then verify_sources; fi
  if (( DO_GREETER )); then greeter_prerequisites; fi
  if (( VERIFY )); then command -v qs >/dev/null || die 'Missing qs. No configuration installed.'; fi
  if [[ " ${GROUPS_SELECTED[*]} " == *' CORE '* ]]; then
    check_features core || die 'Core commands missing. No configuration installed.'
  fi
  if (( DO_LINK )); then section "$((++stage))/$total" 'Link shell'; link_config; fi
  if (( DO_COPY )); then section "$((++stage))/$total" 'Copy shell'; copy_config; fi
  if [[ -n "$SNAPSHOT" ]]; then
    section "$((++stage))/$total" "$action | $SNAPSHOT"
    python3 -B "$TOOLS/maintenance.py" "${maintenance[@]}"
    ok "Undo with ./install.sh --rollback $SNAPSHOT"
  elif (( VERIFY )); then
    python3 -B "$TOOLS/maintenance.py" launch
  fi
  if (( KEYS )); then section "$((++stage))/$total" 'Keybind snippet'; fi
  if (( INTEGRATION )); then section "$((++stage))/$total" 'Compositor snippet'; fi
  verify_installer
  python3 -B "$TOOLS/installer.py" add "$TARGET_DIR" "${FILE_ARGS[@]}"
  if (( DO_GREETER )); then
    section "$((++stage))/$total" 'System greeter'
    verify_installer
    bash "$SCRIPT_DIR/greeter/deploy.sh" --install --expected-sha "$greeter_sha"
  fi
  if [[ -n "${FENESTRA_TUI_LANG:-}" ]]; then
    printf '\n  ━━━  F E N E S T R A   2.1  ━━━\n'
    if [[ "$FENESTRA_TUI_LANG" == ru ]]; then
      ok "Готово  ·  $action  ·  Шагов выполнено: $stage"
      if (( VERIFY )); then ok 'Оболочка запущена. IPC отвечает.'; fi
      if (( KEYS || INTEGRATION )); then info 'Примеры нужно подключить вручную.'; fi
    else
      ok "Complete  ·  $action  ·  $stage steps"
      if (( VERIFY )); then ok 'Shell running. IPC ready.'; fi
      if (( KEYS || INTEGRATION )); then info 'Merge the snippets manually.'; fi
    fi
    info "$TARGET_DIR"
    info './fenestra doctor'
    if (( ! VERIFY )); then printf '  $ qs -p %q\n' "$TARGET_DIR/shell.qml"; fi
    if [[ -n "$SNAPSHOT" ]]; then info "./install.sh --rollback $SNAPSHOT"; fi
  else
    ok "Completed: $action | $stage steps. Check with ./fenestra doctor."
    if (( ACTION_COUNT && ! VERIFY )); then post_install_notes; fi
  fi
}

main
