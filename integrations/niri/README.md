# Use Fenestra glass in the main Niri session

This optional build runs [Niri 26.04](https://github.com/niri-wm/niri/tree/49fc6117fd6c043adaa2ead316b82db5ed735d36) with [Niri-glass](https://github.com/zaroutt/Niri-glass/tree/72ee16331994b43a9460b713b828a218a023a857). It is pinned to those revisions and will not pick up system package fixes automatically. The installer checks both archives, applies the patch locally and builds with Cargo's locked dependency versions. See the upstream repositories for their GPL license files.

## Before switching

Use the Fenestra shell from this checkout. If your Quickshell directory is already linked to this checkout, no relinking is needed. Otherwise follow the [shell installation instructions](../../README.md). Select Glass and enable blur. Keep your existing Niri config. No extra KDL rule is needed for the dedicated v2 lens surfaces. The older `fenestra-controlcenter-glass` lens remains supported for users of the first build; legacy Settings refraction uses a dark palette with light text.

You need a Rust toolchain, curl, tar, sha256sum, patch, pkg-config, and [Niri build dependencies](https://github.com/niri-wm/niri/blob/49fc6117fd6c043adaa2ead316b82db5ed735d36/docs/wiki/Getting-Started.md). Run as your desktop user. The enable command targets a standard systemd user unit running `niri --session` with the normal config path. To check how you log in, run `systemctl --user status niri.service`. A custom launcher can run `FENESTRA_NIRI_GLASS=1 ~/.local/lib/fenestra-niri/niri --session` directly after building, in place of its existing compositor command. Never launch a second main compositor inside your current session.

## Build a candidate, then choose when to switch

On Arch or another distribution with libdisplay-info 0.4+, the pinned Rust binding requires 0.1–0.3 instead. `build` uses the official upstream 0.3.0 source archive from Debian's pool, checked against its pinned SHA-256, to compile a private **static** compatibility library if the detected system version is incompatible. Install Meson, Ninja, Python, hwdata (including `pnp.ids`) and binutils with your normal package manager if needed. No system library is downgraded or replaced, and the finished binary has no direct dynamic dependency on that temporary compatibility library. A supplied compatible pkg-config prefix is also supported. Two parallel build jobs are used by default; `CARGO_BUILD_JOBS` can override this.

From the checkout root, stage a candidate (this does not replace the installed binary):

```sh
./integrations/niri/session.sh build
~/.local/lib/fenestra-niri/niri-candidate --version
```

The build checks the v2 capability marker and parses the optical-rule sample and your default config using the candidate. It stages `niri-candidate` atomically and leaves the current executable in place. If no Niri config exists, create or point `NIRI_CONFIG` to your intended configuration before building.

When satisfied, explicitly promote the candidate, then (for a stock systemd user unit) enable it:

```sh
./integrations/niri/session.sh promote
./integrations/niri/session.sh enable
```

`promote` validates the candidate again and saves the previous installed executable as `niri-previous` before atomically replacing `niri`. Repeatedly promoting the same candidate preserves the previous backup. `enable` adds the known user override for niri.service and reloads the unit definitions; it never promotes a candidate. Neither command restarts the running compositor, alters the system package, login manager, or config.kdl. Save your work and log out and back in on your own terms. If Quickshell runs as an independent systemd service, give that service `Environment=FENESTRA_NIRI_GLASS=1` too. A shell spawned by Niri inherits the flag.

Check `systemctl --user status niri.service` for the local executable, and verify the **running** compositor rather than the on-disk executable:

```sh
niri msg --json version
```

The `compositor` value must end in ` [fenestra-liquid-glass-v2]`. Fenestra only enables v2 optics after receiving that marker from the current `NIRI_SOCKET` with the opt-in flag set. This intentionally rejects ordinary Niri, an unrelated compositor, and an older patched Niri even if the command-line client has been updated. `FENESTRA_NIRI_GLASS=0` or omitting the flag disables the native path.

With a supported floating panel open, `niri msg layers` should list an input-transparent `fenestra-liquid-glass-v2-r<N>` layer, with `<N>` its logical-pixel rounded-corner radius; it covers the actual rounded lens bounds only, not the full-screen input canvas. The compositor performs two blur passes, offset 1, no grain, low chromatic fringing and restricted edge refraction. Its non-xray path (`xray false`) samples actual application windows and lower compositor layers behind the Top-layer lens, without desktop capture. In a stationary fullscreen workspace, the dedicated backdrop's optical effect alone is rendered beneath Overlay and above fullscreen, provided it has an actual empty input region, no keyboard interactivity, no exclusive reservation and valid bounded lens geometry. Ordinary Top content, shadows, popups and input ordering remain unchanged. Simultaneously visible Overlay siblings are above that backing and therefore are not themselves refracted. Lens geometry follows the panel's spatial transition; the native framebuffer effect has no client opacity protocol, so foreground fade is independent and the backing disappears on unmap. The version marker proves compatible code, not that every GPU successfully compiled the optical shaders. On unavailable shaders the compositor suppresses the dedicated backdrop, and the local readable material remains. For complex union shapes (bar islands, dock strips, desktop widgets), the shell keeps its exact normal compositor blur region; that protocol does not preserve independent shape identities needed for per-shape optical refraction.

The [isolated optical fixture](lens-v2-test.kdl) tunes a single v2 namespace and includes separate QA controls for xray and floating test windows. Do **not** apply liquid-glass to full-screen `quickshell` layers or copy unsupported KDL into stock Niri. A stock parser will report `unexpected node liquid-glass`. Validate with the same binary that will run your session. Remove earlier experimental rules to see the defaults.

If you are already running the legacy Fenestra Niri build, you may update the Fenestra shell first: Settings keeps its explicit legacy lens, and other surfaces use normal compositor blur or material fallback. Run `build` separately for v2, then inspect and `promote` the staged candidate when ready. The current running compositor will not activate the new profile; the capability is checked after the next login. No automatic compositor restart is performed.

## Revert

To return to the exact previous Fenestra executable, run `./integrations/niri/session.sh rollback`, then log out and back in. The previous binary is validated with the current config before replacement. The Opt-in systemd override stays intact. If instead you want the distribution's stock Niri, run `./integrations/niri/session.sh disable`. It removes only the matching Fenestra override. **Validate the config with stock Niri before logging in again**; remove optional liquid-glass-only KDL from the stock config if necessary. If graphical login fails, use a text console such as Ctrl+Alt+F3 and run rollback or disable from this checkout. Undo any custom launcher or separate Quickshell service changes manually.


### Output edges

A v2 backing stays mapped while its card crosses an output boundary. On an
axis where the host spans the output with zero margins, the backing keeps
its full size and corner radius. The compositor crops it to the output.
For right or bottom overshoot the anchor follows the overflowing side so a
positive margin cannot shrink the configured surface. A fully hidden card
releases its backing. An inset host still rejects geometry beyond its own
bounds to avoid exposing glass outside the foreground.

The native v2 profile always samples the live framebuffer. The xray control
in the nested fixture uses a separate layer rule and the compositor's
background texture. The [QA guide](../../docs/LIQUID_GLASS_QA.md) describes
how to distinguish them in the captured frames.

### Clear native-glass gradient precision (candidate)

Setting `noise 0` disables the original shader's explicit hash noise.
Clear non-xray native glass nevertheless passes through a series of RGBA8
downsample/upsample targets. Repeated quantization on a smooth dark gradient
can leave visible steps, particularly on a 10-bit output. The precision
candidate uses RGBA16F for these intermediate targets only (native liquid
glass, blur enabled, zero noise), verifying framebuffer completeness at
allocation and falling back to the original format if unsupported. The
capture buffer, blur pass count, radius, offset, refraction and explicit
noise behavior do not change; xray and ordinary blur keep their old path.
A geometry/precision change recreates the relevant cached pyramid.

This costs another 4 bytes per pixel across the pyramid, approximately
10.5 MiB for a 1920 × 1080 lens with three passes (less for smaller panels),
and increases intermediate read/write bandwidth. It does not add a blur
pass or require another shader sample.

To reproduce the offscreen gradient comparison after applying the pinned
patches (requires Python + NumPy, C compiler, EGL and GLES development
libraries; no login/session changes):

```sh
python3 tests/native_glass_precision_probe.py /path/to/niri/src/render_helpers/shaders
```

Measured on Radeon RX 590 GME / radeonsi with the pinned kernels,
three passes and offset 0.1: on the synthetic 10-bit gradient, distinct
red-channel values increased from 36 to 141, and the per-channel
second-difference RMS decreased from 0.998/1.086/1.484 to
0.498/0.540/0.743 LSB. Constant zero-noise input remained identical
throughout both output paths; noise=0.02 deliberately introduced
nonzero variation. Toggling GL_DITHER made no difference on this GPU.
These measurements isolate a quantization artifact but do not establish
that every reported visual texture or display artifact has this cause.
The test exercises the real blur shaders and buffer formats, not the
compositor's activation, allocation fallback, or a physical display.
Stage and validate the candidate before considering promotion.
