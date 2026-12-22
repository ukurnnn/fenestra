#!/usr/bin/env bash
# No existing Wayland display, D-Bus service, home, network, GPU or physical
# input/output device is exposed. Never use a login session as a fallback.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo=$(cd -- "$here/../.." && pwd)
for cmd in bwrap dbus-daemon gdbus qml6 niri qs python3 git timeout; do
    command -v "$cmd" >/dev/null || { echo "Missing required command: $cmd" >&2; exit 1; }
done
revision=$(git -C "$repo" rev-parse --verify HEAD)
if ! git -C "$repo" diff --quiet HEAD -- shell || [[ -n $(git -C "$repo" ls-files --others --exclude-standard -- shell) ]]; then
    revision+=" (modified shell)"
fi
exec timeout --kill-after=3s 7m bwrap --unshare-all --uid 1000 --gid 1000 --die-with-parent --new-session \
    --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib /lib64 \
    --dir /etc --ro-bind /etc/fonts /etc/fonts --ro-bind /etc/ld.so.cache /etc/ld.so.cache \
    --ro-bind "$here/passwd" /etc/passwd --ro-bind "$here/group" /etc/group \
    --ro-bind "$here/machine-id" /etc/machine-id --symlink /usr/lib/os-release /etc/os-release \
    --dev /dev --proc /proc --tmpfs /tmp --tmpfs /run --dir /home \
    --dir /src --ro-bind "$repo/shell" /src/shell --ro-bind "$here" /src/bench \
    --chdir /tmp --clearenv --setenv PATH /usr/bin --setenv LANG C.UTF-8 --setenv HOME /tmp \
    --setenv XDG_RUNTIME_DIR /run --setenv PYTHONDONTWRITEBYTECODE 1 \
    --setenv LIBGL_ALWAYS_SOFTWARE 1 --setenv GALLIUM_DRIVER llvmpipe --setenv LP_NUM_THREADS 2 \
    --setenv BENCH_REVISION "$revision" -- /usr/bin/python3 -B /src/bench/matrix.py "$@"
