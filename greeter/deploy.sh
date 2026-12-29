#!/usr/bin/env bash
# Install or uninstall the Quickshell greetd greeter.
# System-wide paths are managed explicitly; run from a terminal.
set -euo pipefail

src="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
expected=""
slot=""
mode="install"
shared_root="/var/lib/fenestra-greeter-palette"
shared_dir="$shared_root/shared"
palette_helper="$src/palette.py"

usage() {
  cat <<'EOF'
Usage: ./deploy.sh [--install|--plan|--uninstall|--history|--rollback NAME|--recover]
       ./deploy.sh [--sync-theme|--disable-theme-sync]
       ./deploy.sh [--sync-displays|--refresh-displays|--disable-display-sync]

  --install     Install, migrate or update Greeter and Polkit (default)
  --plan        List destinations and check conflicts without privileges
  --uninstall   Back up and remove only a verified Greeter and rule
  --history     List backups and any unfinished transaction (sudo)
  --rollback NAME  Restore a verified backup and save the current pair (sudo)
  --recover     Undo an interrupted transaction (sudo)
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
    --history|--recover|--verify) mode="${1#--}"; shift ;;
    --rollback) mode="rollback"; slot="${2:?Expected backup name}"; shift 2 ;;
    --expected-sha) expected="${2:?Expected plan hash}"; shift 2 ;;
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

# The helper snapshots and hashes inputs as the invoking user. Only verified
# bytes cross sudo. System destinations are fixed in the privileged worker.
exec python3 -I -B -S "$src/deployment.py" "$mode" "$expected" "$slot"
