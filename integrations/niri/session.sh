#!/usr/bin/env bash
# Stage and explicitly promote a user-only build for stock niri.service. Never restart a session.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
config=${XDG_CONFIG_HOME:-$HOME/.config}
app=$HOME/.local/lib/fenestra-niri
candidate=$app/niri-candidate
previous=$app/niri-previous
unit=$config/systemd/user/niri.service.d/90-fenestra-glass.conf
die() { printf '%s\n' "$*" >&2; exit 1; }
dropin() {
    cat <<'UNIT'
# Fenestra Control Center
[Service]
Environment=FENESTRA_NIRI_GLASS=1
ExecStart=
ExecStart="%h/.local/lib/fenestra-niri/niri" --session
UNIT
}
owned() { [[ -f $unit && ! -L $unit ]] && dropin | cmp -s - "$unit"; }
regular_binary() { [[ -f $1 && -x $1 && ! -L $1 ]]; }
check_destination() {
    if [[ -e $1 || -L $1 ]]; then
        regular_binary "$1" || die "Unrecognized binary destination: $1"
    fi
}
# Copy into the same directory and rename only after the complete file exists.
# Neither rebuilding nor promoting touches the running executable's process.
atomic_binary() {
    local src=$1 dest=$2 temp
    regular_binary "$src" || die "Invalid binary: $src"
    check_destination "$dest"
    temp=$(mktemp "$app/.niri.XXXXXX")
    if ! install -m755 "$src" "$temp" || ! mv -fT -- "$temp" "$dest"; then
        rm -f -- "$temp"
        die "Failed to save $dest"
    fi
}
validate_v2() {
    local binary=$1
    regular_binary "$binary" || die "Missing candidate: $binary"
    [[ $("$binary" --version) == *' [fenestra-liquid-glass-v2]' ]] || die 'Native lens capability marker is missing.'
    "$binary" validate -c "$here/lens-v2-test.kdl"
    "$binary" validate
}
case ${1:-} in
    disable)
        if [[ -e $unit || -L $unit ]]; then
            owned || die "Unrecognized override: $unit"
            rm -- "$unit"
        fi
        systemctl --user daemon-reload
        echo 'Stock Niri will start on the next login.'
        exit ;;
    promote)
        validate_v2 "$candidate"
        check_destination "$app/niri"
        if regular_binary "$app/niri"; then
            if cmp -s -- "$candidate" "$app/niri"; then
                echo 'Already promoted; previous binary preserved.'
                exit
            fi
            atomic_binary "$app/niri" "$previous"
        fi
        atomic_binary "$candidate" "$app/niri"
        echo 'Candidate promoted. The current Niri process is unchanged; log out and back in to use it.'
        exit ;;
    rollback)
        regular_binary "$previous" || die 'No saved previous binary.'
        "$previous" validate
        atomic_binary "$previous" "$app/niri"
        echo 'Previous Niri restored for the next login. The current process is unchanged.'
        exit ;;
    build|enable) ;;
    *) die "Usage: $0 build|promote|enable|rollback|disable" ;;
esac
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
if [[ $1 == build ]]; then
    fetch() {
        local dest=$1 url=$2 hash=$3
        curl --fail --location --retry 3 "$url" -o "$work/$dest.tgz"
        printf '%s  %s\n' "$hash" "$work/$dest.tgz" | sha256sum --check
        mkdir "$work/$dest"
        tar -xzf "$work/$dest.tgz" --strip-components=1 -C "$work/$dest"
    }
    # Arch's libdisplay-info >=0.4 is outside the pinned Rust binding's ABI
    # range. Build a verified compatible 0.3.0 static library in this temporary
    # directory instead of changing any system package or global linker path.
    command -v pkg-config >/dev/null || die 'Install pkg-config before building Niri.'
    export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-2}"
    [[ $CARGO_BUILD_JOBS =~ ^[1-9][0-9]*$ ]] || die 'CARGO_BUILD_JOBS must be a positive integer.'
    private_display_info=0
    if ! pkg-config --exists 'libdisplay-info >= 0.1.0' 'libdisplay-info < 0.4.0'; then
        for command in meson ninja python3 readelf; do
            command -v "$command" >/dev/null || die "Compatible libdisplay-info build needs $command and hwdata. Install those build tools or supply a compatible pkg-config prefix."
        done
        hwdata=$(pkg-config --variable=pkgdatadir hwdata 2>/dev/null || true)
        [[ -r ${hwdata:-/usr/share/hwdata}/pnp.ids ]] || die 'Install hwdata (including pnp.ids) before building compatibility libdisplay-info.'
        curl --fail --location --retry 3 'https://deb.debian.org/debian/pool/main/libd/libdisplay-info/libdisplay-info_0.3.0.orig.tar.bz2' -o "$work/display-info.tar.bz2"
        printf '%s  %s\n' 915cc6713b7b2e173a90f9db248fb8994f9668171fecc1e9fded5e36bb34d890 "$work/display-info.tar.bz2" | sha256sum --check
        mkdir "$work/display-info"
        tar -xjf "$work/display-info.tar.bz2" --strip-components=1 -C "$work/display-info"
        meson setup "$work/display-build" "$work/display-info" --prefix "$work/display-prefix" --libdir lib \
            --default-library=static --buildtype=release --wrap-mode=nodownload
        meson compile -C "$work/display-build" -j "$CARGO_BUILD_JOBS"
        meson install -C "$work/display-build"
        export PKG_CONFIG_PATH="$work/display-prefix/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
        export SYSTEM_DEPS_LIBDISPLAY_INFO_LINK=static
        test -f "$work/display-prefix/lib/libdisplay-info.a" || die 'Missing static compatibility library.'
        pkg-config --exists 'libdisplay-info >= 0.1.0' 'libdisplay-info < 0.4.0' || die 'Unable to select compatible libdisplay-info.'
        private_display_info=1
    fi
    fetch niri https://codeload.github.com/niri-wm/niri/tar.gz/49fc6117fd6c043adaa2ead316b82db5ed735d36 \
        dfc4e1dd3320431b550366e1bb85554bb49b73955f7f1a54ea97593c18edbc25
    fetch glass https://codeload.github.com/zaroutt/Niri-glass/tar.gz/72ee16331994b43a9460b713b828a218a023a857 \
        706253bc26397230e0c388f2ffc410a793ed9765a2f9e5ba9133a317fb0c147a
    cp -R "$work/glass"/{src,niri-config} "$work/niri/"
    patch -d "$work/niri" -p1 --batch --fuzz=0 < "$here/fenestra.patch"
    export CARGO_TARGET_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/fenestra-niri/target"
    (cd "$work/niri" && cargo build --locked --release --bin niri)
    built="$CARGO_TARGET_DIR/release/niri"
    if ((private_display_info)); then
        dynamic=$(readelf -d "$built") || die 'Cannot verify static compatibility linkage.'
        [[ $dynamic != *'Shared library: [libdisplay-info'* ]] || die 'Compatibility libdisplay-info was not linked statically.'
    fi
    validate_v2 "$built"
    mkdir -p "$app"
    atomic_binary "$built" "$candidate"
    echo "Built and staged $candidate (installed binary unchanged). Run $0 promote when ready."
    exit
fi
regular_binary "$app/niri" || die 'Run build and promote first.'
if [[ -e $unit || -L $unit ]]; then
    owned || die "Unrecognized override: $unit"
else
    start=$(systemctl --user show niri.service -p ExecStart --value)
    [[ $start =~ argv\[\]=([^[:space:]]*/)?niri[[:space:]]--session[[:space:]]\; ]] || die 'Expected a stock niri.service running niri --session.'
fi
"$app/niri" validate
mkdir -p "$(dirname "$unit")"
if ! owned; then
    dropin > "$work/service.conf"
    (set -C; cat "$work/service.conf" > "$unit")
fi
if ! systemctl --user daemon-reload; then
    echo "Reload failed. Run $0 disable before logging out." >&2
    exit 1
fi
echo 'Fenestra Niri is enabled for the next login. The current session is unchanged.'
