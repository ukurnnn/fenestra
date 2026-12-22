#!/bin/bash
# Render-node only. No display, DRM master, event devices, GPU power management, network or real home.
set -euo pipefail
repo=$(realpath "${1:?checkout}")
mode=${3:-full}
case "$mode" in full|cold-only) ;; *) echo "Use full or cold-only" >&2; exit 2 ;; esac
out=$(realpath "${2:?empty output directory}")
if [[ -n ${SWAY_ROOT:-} ]]; then
    sw=$(realpath "$SWAY_ROOT")
elif [[ -x /usr/bin/sway && -x /usr/bin/swaymsg ]]; then
    sw=/
else
    echo "Sway is required: specify a pre-existing prefix with SWAY_ROOT." >&2; exit 2
fi
# Do not mount a whole prefix: it may be / and contain a live home or sockets.
sway_bind=(--dir /sway --dir /sway/usr --dir /sway/usr/bin
           --ro-bind "$sw/usr/bin/sway" /sway/usr/bin/sway
           --ro-bind "$sw/usr/bin/swaymsg" /sway/usr/bin/swaymsg
           --ro-bind "$sw/usr/lib" /sway/usr/lib)
d=$(cd -- "$(dirname "$0")" && pwd)
revision=$(git -C "$repo" rev-parse --verify HEAD)
if [[ ! -c /dev/dri/renderD128 || ! -x "$sw/usr/bin/sway" || ! -x "$sw/usr/bin/swaymsg" ]]; then
    echo "Missing render node, Sway, or swaymsg; not falling back to software." >&2
    exit 2
fi
if [[ -n $(git -C "$repo" status --porcelain --untracked-files=normal -- shell) ]]; then revision+=" (modified shell)"; fi
if [[ ! -d $out || -n $(find "$out" -mindepth 1 -maxdepth 1 -print -quit) ]]; then
    echo "Expected an existing empty output directory: $out" >&2
    exit 2
fi
exec timeout -k 3s 9m bwrap --unshare-all --uid 1000 --gid 1000 --die-with-parent --new-session \
 --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib /lib64 --dir /etc \
 --ro-bind /etc/fonts /etc/fonts --ro-bind /etc/ld.so.cache /etc/ld.so.cache \
 --ro-bind "$repo/tests/performance/passwd" /etc/passwd --ro-bind "$repo/tests/performance/group" /etc/group \
 --ro-bind "$repo/tests/performance/machine-id" /etc/machine-id --symlink /usr/lib/os-release /etc/os-release \
 --dev /dev --dir /dev/dri --dev-bind /dev/dri/renderD128 /dev/dri/renderD128 --ro-bind /sys /sys \
 --tmpfs /tmp --tmpfs /run --dir /home --proc /proc --ro-bind "$repo/shell" /src/shell \
 --ro-bind "$repo/tests/performance" /src/bench "${sway_bind[@]}" --ro-bind "$d" /runner --bind "$out" /result \
 --chdir /tmp --clearenv --setenv PATH /sway/usr/bin:/usr/bin --setenv LD_LIBRARY_PATH /sway/usr/lib \
 --setenv HWBENCH_MODE "$mode" --setenv LANG C.UTF-8 --setenv HOME /tmp/home --setenv USER tester --setenv REV "$revision" \
 --setenv PYTHONDONTWRITEBYTECODE 1 --setenv XDG_RUNTIME_DIR /run/private --setenv NO_COLOR 1 \
 -- /usr/bin/python3 -B /runner/run.py
