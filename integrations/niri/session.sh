#!/usr/bin/env bash
# Install a user-only build for the stock niri.service. Never restart a session.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
config=${XDG_CONFIG_HOME:-$HOME/.config}
app=$HOME/.local/lib/fenestra-niri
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
case ${1:-} in
    disable)
        if [[ -e $unit || -L $unit ]]; then
            owned || die "Unrecognized override: $unit"
            rm -- "$unit"
        fi
        systemctl --user daemon-reload
        echo 'Stock Niri will start on the next login.'
        exit ;;
    build|enable) ;;
    *) die "Usage: $0 build|enable|disable" ;;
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
    fetch niri https://codeload.github.com/niri-wm/niri/tar.gz/49fc6117fd6c043adaa2ead316b82db5ed735d36 \
        dfc4e1dd3320431b550366e1bb85554bb49b73955f7f1a54ea97593c18edbc25
    fetch glass https://codeload.github.com/zaroutt/Niri-glass/tar.gz/72ee16331994b43a9460b713b828a218a023a857 \
        706253bc26397230e0c388f2ffc410a793ed9765a2f9e5ba9133a317fb0c147a
    cp -R "$work/glass"/{src,niri-config} "$work/niri/"
    patch -d "$work/niri" -p1 --batch --fuzz=0 < "$here/fenestra.patch"
    export CARGO_TARGET_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/fenestra-niri/target"
    (cd "$work/niri" && cargo build --locked --release --bin niri)
    built="$CARGO_TARGET_DIR/release/niri"
    [[ $("$built" --version) == *' [fenestra-liquid-glass-v2]' ]] || die 'Native lens capability marker is missing.'
    "$built" validate -c "$here/lens-v2-test.kdl"
    "$CARGO_TARGET_DIR/release/niri" validate
    mkdir -p "$app"
    temp=$(mktemp "$app/niri.XXXXXX")
    install -m755 "$CARGO_TARGET_DIR/release/niri" "$temp"
    mv -fT "$temp" "$app/niri"
    echo "Built $app/niri"
    exit
fi
[[ -x $app/niri ]] || die 'Run build first.'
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
