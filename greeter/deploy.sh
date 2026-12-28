#!/usr/bin/env bash
# Install or uninstall the Quickshell greetd greeter.
# System-wide paths are managed explicitly; run from a terminal.
set -euo pipefail

src="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
dst="/etc/xdg/quickshell/greeter"
polkit_dst="/etc/polkit-1/rules.d/50-greeter.rules"
components=(greeter_displays.py SeatBackdrop.qml SeatBrand.qml SeatKeyboard.qml NetworkStatus.qml LockBattery.qml Indicators.js)
mode="install"
shared_root="/var/lib/fenestra-greeter-palette"
shared_dir="$shared_root/shared"
palette_helper="$src/palette.py"

usage() {
  cat <<'EOF'
Usage: ./deploy.sh [--install|--uninstall|--sync-theme|--disable-theme-sync]
       ./deploy.sh [--sync-displays|--refresh-displays|--disable-display-sync]

  --install     Install greeter files and polkit rule (default)
  --plan        List destinations and check conflicts without privileges
  --uninstall   Remove greeter files and polkit rule installed by this script
  --sync-theme  Explicitly share this account's committed Matugen colors with the greeter
  --disable-theme-sync  Disable the shared palette; use legacy/built-in colors
  --sync-displays  Authorize publishing active monitor modes, scale and orientation
  --refresh-displays  Update an authorized display snapshot without sudo
  --disable-display-sync  Revoke display sharing and return to compositor defaults
  -h, --help    Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install) mode="install"; shift ;;
    --plan) mode="plan"; shift ;;
    --uninstall) mode="uninstall"; shift ;;
    --sync-theme) mode="sync-theme"; shift ;;
    --disable-theme-sync) mode="disable-theme-sync"; shift ;;
    --sync-displays|--refresh-displays|--disable-display-sync) mode="${1#--}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

require_file() {
  local f="$1"
  [[ -f "$f" ]] || { echo "Missing required file: $f" >&2; exit 1; }
}

# Fixed shared path, outside any user's home. /var/lib and our root-owned
# 0755 parent prevent an unprivileged account replacing the directory entry.
# Never chown or remove an attacker-selected path or traverse share contents.
check_shared_root() {
  if [[ -L "$shared_root" || -L "$shared_dir" ]]; then
    echo "Refusing symlinked greeter share directory." >&2; exit 1
  fi
  if [[ -e "$shared_root" ]]; then
    if [[ ! -d "$shared_root" || "$(stat -c '%u' -- "$shared_root")" != 0 ]]; then
      echo "Greeter share root must belong to root." >&2; exit 1
    fi
    local perms
    perms="$(stat -c '%a' -- "$shared_root")"
    if (( (8#$perms & 022) != 0 )); then
      echo "Greeter share root must not be writable by group/others." >&2; exit 1
    fi
  fi
  if [[ -e "$shared_dir" && ! -d "$shared_dir" ]]; then
    echo "Invalid greeter share directory." >&2; exit 1
  fi
}

kind="palette"
publish="publish"
snapshot="matugen-colors.json"
case "$mode" in
  sync-displays|disable-display-sync|refresh-displays)
    shared_root="/var/lib/fenestra-greeter-displays"
    shared_dir="$shared_root/shared"
    kind="display settings"
    publish="publish-displays"
    snapshot="outputs.json"
    if [[ "$mode" == "refresh-displays" ]]; then
      exec python3 -I -B -S "$palette_helper" "$publish" --require
    fi ;;
esac

if [[ "$mode" == "sync-theme" || "$mode" == "sync-displays" ]]; then
  # The consent belongs to the desktop account invoking this command, not the
  # root account. Only the directory assignment requires administrator consent.
  if (( EUID == 0 )); then
    echo "Run --$mode from your normal desktop account (not sudo)." >&2; exit 1
  fi
  require_file "$palette_helper"
  command -v python3 >/dev/null || { echo "Missing python3." >&2; exit 1; }
  check_shared_root
  sudo install -d -m 755 -o root -g root -- "$shared_root"
  sudo install -d -m 755 -o "$(id -u)" -g "$(id -g)" -- "$shared_dir"
  # After opt-in the regular desktop process can atomically replace data only.
  python3 -I -B -S "$palette_helper" "$publish" --require
  echo "Greeter now follows this account’s $kind at its next launch."
  echo "No wallpaper, credentials, login session or service was changed."
  exit 0
fi

if [[ "$mode" == "disable-theme-sync" || "$mode" == "disable-display-sync" ]]; then
  check_shared_root
  if [[ -d "$shared_dir" ]]; then
    # Invalidate any previous snapshot by revoking publisher ownership. Do not
    # traverse any user-owned files inside the directory. Remove only the
    # known snapshot after revoking write access.
    sudo chown root:root -- "$shared_dir"
    sudo chmod 755 -- "$shared_dir"
    sudo rm -f -- "$shared_dir/$snapshot"
  fi
  echo "Greeter $kind sharing disabled."
  exit 0
fi

if [[ "$mode" == install || "$mode" == plan ]]; then
  require_file "$src/launch.sh"
  require_file "$src/shell.qml"
  require_file "$src/sessions.py"
  require_file "$palette_helper"
  require_file "$src/50-greeter.rules"
  for name in "${components[@]}"; do require_file "$src/$name"; done

  files=(shell.qml sessions.py palette.py "${components[@]}")
  if [[ "$mode" == plan ]]; then
    printf 'sudo mkdir -p /etc/xdg/quickshell /etc/polkit-1/rules.d\n'
    printf 'sudo install (root:root) 0755 %s/  0644 %s\n' "$dst" "$polkit_dst"
    printf '  0755 %s/launch.sh\n' "$dst"
    printf '  0644 %s\n' "${files[@]/#/$dst/}"
    echo "Polkit grants login1 reboot/power-off to greeter. No service restart or display manager switch."
  fi
  for path in "$dst" "$polkit_dst"; do
    if [[ -e "$path" || -L "$path" ]]; then
      echo "Conflict: $path already exists. Review it manually before deployment." >&2
      exit 1
    fi
  done
  [[ "$mode" != plan ]] || exit 0

  # A rules directory may not be searchable by the desktop user. Recheck as root.
  sudo mkdir -p -- /etc/xdg/quickshell /etc/polkit-1/rules.d
  if ! sudo test ! -e "$polkit_dst" || ! sudo test ! -L "$polkit_dst"; then
    echo "Cannot confirm an unused Polkit rule path" >&2
    exit 1
  fi
  sudo mkdir -m 755 -- "$dst"
  sudo install -m 755 -o root -g root -- "$src/launch.sh" "$dst/launch.sh"
  for name in "${files[@]}"; do
    sudo install -m 644 -o root -g root -- "$src/$name" "$dst/"
  done
  sudo install -m 644 -o root -g root -- "$src/50-greeter.rules" "$polkit_dst"

  echo "Installed greeter files to $dst"
  echo "Installed polkit rule to $polkit_dst"
  echo
  echo "To enable greetd instead of your current display manager:"
  echo "  sudo systemctl disable <your-display-manager>"
  echo "  sudo systemctl enable greetd"
  echo "  reboot"
  echo
  echo "If login fails after reboot, switch to a TTY (Ctrl+Alt+F3), log in, and restore your DM:"
  echo "  sudo systemctl disable greetd"
  echo "  sudo systemctl enable --now <your-display-manager>"
  echo "  Logs: /var/lib/greeter/quickshell.log and journalctl -u greetd -b"
  exit 0
fi

# Uninstall: remove only known files/dir managed by this greeter.
if [[ -L "$dst" || -L "$polkit_dst" ]]; then
  echo "Refusing to remove symlinked target: $dst or $polkit_dst" >&2
  exit 1
fi

if [[ -d "$dst" ]]; then
  for f in "$dst/launch.sh" "$dst/shell.qml" "$dst/sessions.py" "$dst/palette.py" "${components[@]/#/$dst/}"; do
    if [[ -e "$f" || -L "$f" ]]; then
      sudo rm -f -- "$f"
    fi
  done
  # Remove directory only if empty after removing managed files.
  sudo rmdir -- "$dst" 2>/dev/null || echo "Left $dst in place (not empty or not removable)."
fi

if [[ -f "$polkit_dst" ]]; then
  sudo rm -f -- "$polkit_dst"
fi

echo "Greeter uninstall step complete."
echo "If you enabled greetd, disable it manually and re-enable your display manager as needed."
