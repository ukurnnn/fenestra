#!/usr/bin/env bash
# Export only the exact, tested native-optics executable and reproducibility
# metadata. This is a disposable CI artifact, not an installer or release.
set -euo pipefail
[[ $# == 4 ]] || { echo 'usage: export-native-candidate.sh BINARY NEW_OUTPUT_DIR HEAD_SHA CHECKOUT_SHA' >&2; exit 2; }
candidate=$1
out=$2
head_sha=$3
checkout_sha=$4
[[ $head_sha =~ ^[0-9a-f]{40}$ && $checkout_sha =~ ^[0-9a-f]{40}$ ]]
[[ -f $candidate && ! -L $candidate && -x $candidate ]]
[[ ! -e $out && ! -L $out ]]
version=$("$candidate" --version)
[[ $version == *' [fenestra-liquid-glass-v2]'* ]]
mkdir -m 755 -- "$out"
install -m 755 -- "$candidate" "$out/niri-candidate"
cmp -- "$candidate" "$out/niri-candidate"
(
    cd -- "$out"
    sha256sum niri-candidate > SHA256SUMS
    sha256sum --check SHA256SUMS
    printf '%s\n' "$version" > VERSION
    printf 'head_sha=%s\ncheckout_sha=%s\n' "$head_sha" "$checkout_sha" > SOURCE
    readelf -d niri-candidate | grep -E '\((NEEDED|RPATH|RUNPATH)\)' > LINKAGE
    ldd ./niri-candidate >> LINKAGE
    ! grep -Fq 'not found' LINKAGE
)
