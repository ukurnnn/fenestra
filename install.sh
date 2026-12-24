#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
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
  -g, --greeter         Install the greetd greeter (requires sudo)
  -a, --all             Install deps and link config (legacy shortcut)
  -y, --yes             Skip Fenestra prompts; package-manager confirmations stay on
  -n, --dry-run         Show actions without making changes
      --no-aur          Do not use an AUR helper (Arch)
      --aur-helper CMD  Use a specific AUR helper (yay/paru)
      --target DIR      Install/link target (default: ~/.config/quickshell)
      --print-deps      Print dependency groups and exit
      --check           Read-only feature availability check (no installs)
      --update          Atomic copied-config update; keep settings and recovery copy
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
  - --greeter modifies system configuration under /etc and /var/lib/greeter.
  - --target changes the QML location only; settings still use XDG_CONFIG_HOME/quickshell.
  - For upgrades use --update (default target), not --copy, to retain existing settings.
EOF
}

run() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf '%s[dry]%s %q' "$DIM" "$RESET" "$1"
    shift || true
    for arg in "$@"; do printf ' %q' "$arg"; done
    printf '\n'
    return 0
  fi
  "$@"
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
  networkmanager bluez bluez-utils
)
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
  for group in CORE AUDIO NETWORK CLIPBOARD SCREENSHOT THEMING FONTS OPTIONAL GREETER; do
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
Wallpaper picker: optional awww|swww (manual setup; existing daemon required to apply).
No wallpaper manager or MPRIS CLI is installed or started: native media controls use D-Bus.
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
    --plain) PLAIN=1; plain_output; shift ;;
    --print-deps) PRINT_DEPS=1; shift ;;
    *) die "Unknown option: $1 (use --help)" ;;
  esac
done

if [[ "$PRINT_DEPS" -eq 1 ]]; then
  print_deps
  exit 0
fi

if [[ $((DO_LINK + DO_COPY + DO_UPDATE)) -gt 1 ]]; then
  die "Choose only one of --link, --copy, --update"
fi
if [[ "$CHECK_ONLY" -eq 1 ]]; then
  banner; check_features; exit $?
fi

if [[ $((DO_DEPS + DO_LINK + DO_COPY + DO_GREETER + DO_UPDATE + DO_APPS)) -eq 0 ]]; then
  [[ -t 0 && "$ASSUME_YES" -eq 0 ]] || die "Select an explicit action (see --help)"
  banner
  section 00 'Choose installation mode'
  printf '%s\n' '  [1] Install dependencies + copy (recommended for local config)'     '  [2] Install dependencies + link (developer checkout)'     '  [3] Update existing copy, preserve settings (stop Quickshell first)'     '  [4] Check system only' '  [5] Greeter (system-wide; separate confirmation)' '  [6] Optional desktop apps: terminal, file manager, image viewer' '  [0] Exit without changes'
  read -r -p '  Select [0]: ' selection || selection=0
  case "$selection" in
    1) DO_DEPS=1; DO_COPY=1;; 2) DO_DEPS=1; DO_LINK=1;;
    3) DO_UPDATE=1;; 4) check_features; exit $?;; 5) DO_GREETER=1;; 6) DO_APPS=1;;
    0|'') exit 0;; *) die 'Invalid selection';;
  esac
else
  banner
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
  if [[ "$DRY_RUN" -eq 0 ]] && ! command -v sudo >/dev/null 2>&1; then
    error "Package installation needs sudo. Install the listed packages as an administrator, then run --check and --copy/--link as your desktop user."
    return 1
  fi
  local cmd=(sudo pacman -S --needed)
  # --yes covers Fenestra prompts, not package replacements or conflict resolution.
  cmd+=("${pkgs[@]}")
  run "${cmd[@]}"
}

aur_install() {
  local helper="$1"; shift
  local pkgs=("$@")
  [[ ${#pkgs[@]} -eq 0 ]] && return 0
  local cmd=("$helper" -S --needed)
  # --yes covers Fenestra prompts, not package replacements or conflict resolution.
  cmd+=("${pkgs[@]}")
  run "${cmd[@]}"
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
    if pacman -T "$p" >/dev/null 2>&1; then
      continue
    elif pacman -Si "$p" >/dev/null 2>&1; then
      _repo+=("$p")
    else
      _aur+=("$p")
    fi
  done
}

install_deps_arch() {
  info "Detected Arch Linux (pacman)."
  info 'Fresh Arch audio packages may enable upstream user sockets; Fenestra itself does not start or enable services.'
  info "Using pacman --needed (no -Sy/-Syu). If packages are not found, run: sudo pacman -Syu"

  local helper=""
  if [[ "$NO_AUR" -eq 0 ]]; then
    helper="$(detect_aur_helper || true)"
  fi
  [[ -n "$helper" ]] && info "AUR helper: $helper" || warn "No AUR helper found (yay/paru). AUR-only packages may need manual install."

  local groups=(DEPS_CORE DEPS_AUDIO DEPS_NETWORK DEPS_CLIPBOARD DEPS_SCREENSHOT DEPS_THEMING DEPS_FONTS DEPS_OPTIONAL)
  local all_pkgs=()
  local g p
  for g in "${groups[@]}"; do
    local -n arr="$g"
    local resolved=()
    if [[ "$g" == DEPS_AUDIO ]] && pacman -T pulse-native-provider >/dev/null 2>&1 && ! pacman -T pipewire-pulse >/dev/null 2>&1; then
      info 'Existing PulseAudio-compatible server kept. The Fenestra native mixer requires a PipeWire audio session; changing audio stacks is a separate choice.'
      resolved=(libpulse cava)
    elif [[ "$g" == DEPS_AUDIO ]] && pacman -T pipewire-session-manager >/dev/null 2>&1; then
      # Real package names are not exhaustive (e.g. custom policy managers).
      # pipewire-pulse already accepts any provider of this virtual dependency.
      for p in "${arr[@]}"; do [[ "$p" == 'wireplumber|pipewire-media-session' ]] || resolved+=("$p"); done
    else
      mapfile -t resolved < <(resolve_group_arch "${arr[@]}")
    fi
    all_pkgs+=("${resolved[@]}")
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
    info "Installing repo packages (${#repo_pkgs[@]}): ${repo_pkgs[*]}"
    pacman_install "${repo_pkgs[@]}" || die "Repository package installation failed; configuration left untouched."
  fi

  if [[ ${#aur_pkgs[@]} -gt 0 ]]; then
    if [[ -n "$helper" && "$NO_AUR" -eq 0 ]]; then
      info "Installing AUR packages (${#aur_pkgs[@]}): ${aur_pkgs[*]}"
      aur_install "$helper" "${aur_pkgs[@]}" || warn "AUR packages incomplete; check availability below."
    else
      warn "AUR packages not installed automatically: ${aur_pkgs[*]}"
      warn "Install them manually with an AUR helper, e.g.: yay -S ${aur_pkgs[*]}"
    fi
  fi

  if [[ "$DRY_RUN" -eq 0 ]]; then check_features || die "Core commands missing after dependency installation"; else info "Dry run: no packages were installed."; fi
}

install_starter_apps() {
  local missing=() pkg
  for pkg in "${STARTER_APPS[@]}"; do
    if starter_role_present "$pkg"; then
      info "Existing app for $pkg role kept."
      if [[ "$pkg" == kitty ]] && command -v pacman >/dev/null 2>&1 && ! upgrade_launcher_present; then
        # Do not install a second terminal or assume an unknown terminal supports -e.
        info "Pacman updates can use the existing terminal via xdg-terminal-exec."
        missing+=(xdg-terminal-exec)
      fi
    else missing+=("$pkg"); fi
  done
  if [[ ${#missing[@]} -eq 0 ]]; then ok 'All starter roles are already covered.'; return 0; fi
  if ! command -v pacman >/dev/null 2>&1; then
    warn "Install equivalent starter apps manually for these roles: ${missing[*]}"; return 0
  fi
  for pkg in "${missing[@]}"; do
    pacman -Si "$pkg" >/dev/null 2>&1 || die "No repository candidate for $pkg. Check your Arch mirrors and full system update; nothing installed."
  done
  info "Starter apps for missing roles only: ${missing[*]}"
  pacman_install "${missing[@]}" || die 'Starter app installation failed.'
}

install_deps_generic() {
  warn "Automatic dependency installation is not implemented for this system."
  warn "Install dependencies manually. Summary:"
  echo
  print_deps
  echo
  if [[ "$DRY_RUN" -eq 0 ]]; then check_features || die "Install core requirements manually before installing the configuration."; fi
}

install_deps() {
  if command -v pacman >/dev/null 2>&1; then
    install_deps_arch
  elif command -v apt-get >/dev/null 2>&1 || command -v dnf >/dev/null 2>&1 || command -v zypper >/dev/null 2>&1; then
    install_deps_generic
  else
    install_deps_generic
  fi
}

backup_path() {
  local p="$1"
  local ts
  ts="$(date +%Y%m%d-%H%M%S)"
  local bak="${p}.bak.${ts}"
  while [[ -e "$bak" || -L "$bak" ]]; do
    bak="${bak}.$RANDOM"
  done
  echo "$bak"
}

ensure_parent_dir() {
  local dir
  dir="$(dirname -- "$1")"
  [[ -d "$dir" ]] || run mkdir -p "$dir"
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
  local dst="$1" mode="$2"
  BACKUP=""
  if [[ -e "$dst" || -L "$dst" ]]; then
    warn "Target exists: $dst (use --update to retain settings in a copied configuration)"
    BACKUP="$(backup_path "$dst")"
    if ! confirm "Backup to $BACKUP and replace with $mode?"; then
      warn "Skipping $mode step."
      return 1
    fi
  fi
}

publish_stage() {
  local stage="$1" dst="$2" tmp="$3"
  if [[ -n "$BACKUP" ]]; then
    if ! mv -- "$dst" "$BACKUP"; then rm -rf -- "$tmp"; die "Could not back up target"; fi
    ok "Backed up to $BACKUP"
  fi
  if ! mv -T -- "$stage" "$dst"; then
    if [[ -n "$BACKUP" && ! -e "$dst" && ! -L "$dst" ]]; then mv -- "$BACKUP" "$dst" || warn "Restore manually: $BACKUP"; fi
    rm -rf -- "$tmp"
    die "Could not publish configuration"
  fi
  rmdir -- "$tmp"
}

link_config() {
  local src dst tmp
  src="$(cd -- "$SCRIPT_DIR/shell" && pwd -P)"
  dst="$(target_path)" || exit 1
  if [[ -L "$dst" && "$src" -ef "$dst" ]]; then ok "Already linked to this checkout"; return; fi
  prepare_replacement "$dst" symlink || return 0
  if [[ "$DRY_RUN" -eq 1 ]]; then
    ensure_parent_dir "$dst"
    [[ -z "$BACKUP" ]] || run mv -- "$dst" "$BACKUP"
    run ln -s -- "$src" "$dst"
    info "Would link $dst -> $src"; return
  fi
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
  [[ ! -L "$dst" || ! "$src" -ef "$dst" ]] || warn "Replacing the link itself, not the checkout it points to."
  prepare_replacement "$dst" copy || return 0
  if [[ "$DRY_RUN" -eq 1 ]]; then
    ensure_parent_dir "$dst"
    info "Would stage a fresh configuration without runtime settings."
    [[ -z "$BACKUP" ]] || run mv -- "$dst" "$BACKUP"
    info "Would copy config to $dst"; return
  fi
  command -v python3 >/dev/null 2>&1 || die 'Python 3 is required for copy'
  ensure_parent_dir "$dst"
  tmp="$(mktemp -d -- "$(dirname -- "$dst")/.fenestra-stage.XXXXXX")"
  # Reuse the maintenance backend so fresh copies and updates use precisely the
  # same file exclusion/redaction and revision-stamping rules.
  if ! python3 -B -c 'import sys; sys.path.insert(0, sys.argv[1]); from maintenance import stage; from pathlib import Path; stage(Path(sys.argv[2]))' "$src/tools" "$tmp/quickshell"; then
    rm -rf -- "$tmp"; die "Could not stage fresh config; original target untouched"
  fi
  publish_stage "$tmp/quickshell" "$dst" "$tmp"
  ok "Copied config to $dst"
}

install_greeter() {
  local deploy="$SCRIPT_DIR/greeter/deploy.sh"
  [[ -f "$deploy" ]] || die "Greeter deploy script not found: $deploy"

  warn "This will install files into /etc/xdg/quickshell/greeter and /etc/polkit-1/rules.d (sudo)."
  if [[ "$DRY_RUN" -eq 0 ]]; then
    command -v greetd >/dev/null 2>&1 || die "Install greetd before --greeter (separate system dependency)."
    getent passwd greeter >/dev/null && getent group greeter >/dev/null || die "Existing greeter user and group required; see greeter/deploy.sh."
  fi
  warn "Polkit rule allows login1 reboot/power-off actions for user 'greeter' (see greeter/50-greeter.rules)."
  if ! confirm "Proceed with greeter installation?"; then
    warn "Skipping greeter installation."
    return 0
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    info "[dry] would run: (cd '$SCRIPT_DIR/greeter' && bash ./deploy.sh --install)"
    return 0
  fi

  ( cd -- "$SCRIPT_DIR/greeter" && bash ./deploy.sh --install )
  ok "Greeter installed."
  echo "  To enable greetd instead of your current display manager, follow the instructions printed above."
  echo "  To uninstall: (cd '$SCRIPT_DIR/greeter' && bash ./deploy.sh --uninstall)"
}

update_config() {
  [[ "$(realpath -ms -- "$TARGET_DIR")" == "$(realpath -ms -- "$DEFAULT_TARGET")" ]] || die '--update supports the default XDG config path; use maintenance.py for a separate XDG_CONFIG_HOME.'
  command -v python3 >/dev/null 2>&1 || die 'Python 3 is required for update'
  [[ -f "$TARGET_DIR/shell.qml" && -f "$TARGET_DIR/BarConfig.qml" ]] || die 'No existing Fenestra config found; use --copy or --link.'
  confirm 'Quickshell stopped? Exchange configuration, keep settings and create recovery copy?' || { warn 'Skipped update'; return; }
  run python3 -B "$SCRIPT_DIR/shell/tools/maintenance.py" update
  if [[ "$DRY_RUN" -eq 0 ]]; then ok 'Updated. Keep the printed recovery directory name for rollback.'; fi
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
  local stage=0 total=$((DO_DEPS + DO_LINK + DO_COPY + DO_GREETER + DO_UPDATE + DO_APPS))
  if [[ "$DRY_RUN" -eq 1 ]]; then warn 'DRY RUN - no changes'; fi
  if [[ "$DO_DEPS" -eq 1 ]]; then section "$((++stage))/$total" 'Dependencies'; install_deps; fi
  if [[ "$DO_APPS" -eq 1 ]]; then section "$((++stage))/$total" 'Optional desktop apps'; install_starter_apps; fi
  if [[ "$DO_LINK" -eq 1 ]]; then section "$((++stage))/$total" 'Link shell'; link_config; fi
  if [[ "$DO_COPY" -eq 1 ]]; then section "$((++stage))/$total" 'Copy shell'; copy_config; fi
  if [[ "$DO_UPDATE" -eq 1 ]]; then section "$((++stage))/$total" 'Update with recovery'; update_config; fi
  if [[ "$DO_GREETER" -eq 1 ]]; then section "$((++stage))/$total" 'Optional greeter'; install_greeter; fi
  if [[ "$DRY_RUN" -eq 1 ]]; then info 'Preview complete. No changes were made.'; else post_install_notes; fi
}

main "$@"
