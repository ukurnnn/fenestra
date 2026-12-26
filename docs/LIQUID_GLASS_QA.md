# Liquid Glass acceptance checks

The reference is [Apple Human Interface Guidelines — Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
and [Meet Liquid Glass](https://developer.apple.com/videos/play/wwdc2025/219/), interpreted for
Fenestra rather than copying the Apple interface. The effect belongs to the functional
layer (navigation, floating controls and primary panel boundaries), not every content row.
The regular material protects text over dense content; the clear material should be
reserved for smaller controls above rich content. Highlights should follow interaction
rather than animate unconditionally. Non-Glass themes are not part of this visual change.

## Pass criteria

| Claim | Evidence required |
| --- | --- |
| Real background, not wallpaper | A separate Wayland client with an ordinary maximized (not fullscreen) application window fills the private output and visibly repaints while Settings stays mapped. The private config uses DND for unrelated notification banners; the nested compositor skips its startup hotkey overlay. |
| Native optical refraction | A verified running Niri-glass v2 compositor bends a live, independent, phase-inverted stripe pattern in opposite directions at opposite edges of the same transparent lens. The lens has no client texture, screenshot or shader; both edge-normal displacements must be at least 2 logical pixels with improved correlation over zero displacement. A mere layer namespace, translucency or blur is **not** proof. |
| Fullscreen native optics | The isolated real witness enters true fullscreen; an ordinary Top marker disappears while an Overlay marker remains visible. The same broad displacement/correlation thresholds must pass over the live fullscreen window with exactly one passive native Top namespace, unchanged pixels outside the lens and no lingering effect after unmap. The independent app must receive a real click beneath the lens. Exiting fullscreen must restore Top and pass the same optical thresholds again. |
| Readable regular glass | The actual local painted backing under primary labels retains at least 4.5:1 contrast, using the fifth-percentile local sample (3:1 for isolated symbol glyphs). Measure over both bright and dark patterned cells; do not infer contrast from alpha alone. |
| Graceful fallback | Stock Sway/Niri and supported Hyprland fallback preserve readable panel content without pretending to provide native optical displacement. |
| Geometry and interaction | Four bar edges at 100% and 150% font scale; 150% horizontal check repeats all bar styles, with text line boxes contained by their actual clock backing; reduced motion uses zero movement duration; switching Classic → Material → Glass must not alter the settled clock geometry. |
| Visual review | Inspect full screenshots for original content visible at clear rim, coherent reflections, rounded edges without rectangles beyond the lens, no layered-glass clutter, no distracting perpetual movement, and no content or input regression. |

Native refraction is optional. The ordinary software-rendered test is a regression
check for geometry and backing contrast, **not** a substitute for the native test.
An optical fixture samples image pixels rather than dynamically reading a user's
desktop. The screenshot process is restricted to a disposable output containing
only synthetic content.

## Run on a private Wayland display

Use a fresh session bus and a private runtime directory. The test reuses the same
isolated shell entry point, synthetic services, and protection checks as
`tests/test_bar_edges_ipc.py`. Never run it on a login compositor/session bus.
For the software fallback baseline, e.g. in the CI Debian environment:

```sh
dbus-run-session -- bash -eu <<'TEST'
export XDG_RUNTIME_DIR=$(mktemp -d)
unset WAYLAND_DISPLAY DISPLAY SWAYSOCK
export WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
export QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software FENESTRA_TEST_IPC=1
export FENESTRA_TEST_GLASS_VISUAL=1
export FENESTRA_GLASS_VISUAL_FRAMES=/tmp/fenestra-glass-visual-frames
sway -c /dev/null &
pid=$!
trap 'kill "$pid" || true; rm -rf "$XDG_RUNTIME_DIR"' EXIT
for i in {1..100}; do
    for sock in "$XDG_RUNTIME_DIR"/wayland-*; do
        if [ -S "$sock" ]; then export WAYLAND_DISPLAY=$(basename "$sock"); break 2; fi
    done
    sleep .1
done
test -n "$WAYLAND_DISPLAY"
python3 -B -m unittest discover -s tests -p test_glass_visual_ipc.py -v
TEST
```

The test emits optional P6 PPM screenshots, avoiding a Pillow dependency and
keeping software CI distinct from native rendering. For conventional screenshot
reviews convert the selected PPM files to lossless PNG without resampling.

For the native test, start the **actual** Fenestra-compatible Niri-glass v2
build on an isolated Wayland display and session bus, with a single logical
output at least 800×500. Use the actual compositor's private `NIRI_SOCKET`
and point `niri` on PATH to its matching binary. Do not copy the user's ordinary
runtime or session bus and do not install or reload their main compositor.
Set `FENESTRA_TEST_NATIVE_GLASS=1 FENESTRA_TEST_IPC=1 QT_QPA_PLATFORM=wayland`,
leave `QT_QUICK_BACKEND=software` unset for real rendering, and run the same
test module. The test requires the running IPC version marker, and verifies
the production Settings namespace as well as an entirely transparent native
probe namespace `fenestra-liquid-glass-v2-r24`. A second native test toggles the
independent witness into stationary fullscreen. It checks ordinary Top and
Overlay markers, rejects an input-active lookalike, compares every pixel
outside the lens rectangle, clicks through the backing and checks
displacement again after the application leaves fullscreen.

### Reproducing output-edge problems

Dispatch **Liquid Glass QA** from the branch under test with both native
options enabled. The native job builds the pinned compositor in a temporary
account and starts it under headless Sway. Its test config is
[`lens-v2-test.kdl`](../integrations/niri/lens-v2-test.kdl). The output scale
changes during this test. Never run it in a login session.

The layer-shell check moves the actual native adapter by Wayland pointer
events. The floating-window check uses xdg-toplevel move requests. Both
cover four sides and four corners at 1× and 1.25×, with a 16 px gap, exact
contact and 8 px overshoot. Each placement is measured during a pointer
grab and after release. Each path must report 192 observations including
both live framebuffer and xray controls.

A color marker changes on three successive captures per observation.
The changing marker proves a repaint occurred. Pixels of the static glass
must agree across those captures. For the v2 profile, staggered stripes
under the lens give the correlation test a usable reference at arbitrary
positions. The visible shoulder must bend inward by at least 2 logical
pixels, with correlation above 0.75 and improvement over zero above 0.01.
The separate xray layer must keep its textured backdrop when the foreground
application inverts its pattern. Xray is deliberately disabled in the
production v2 profile.

A faster layer-lifetime check runs on isolated Sway as part of the ordinary
overlay IPC suite. It checks one-pixel overshoot and repeated contact in
both directions. It cannot certify native GPU behavior.

Native tests and patterned fallback checks are opt-in due capture overhead.
The two dependency-free pixel-math tests run in ordinary unittest discovery.
The native job records PPM and PNG frames plus compositor logs. Nested
Mesa software rendering does not measure hardware performance, scanout
behavior or multi-output timing. Report skipped checks as unavailable.
