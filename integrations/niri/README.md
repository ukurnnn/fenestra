# Use Fenestra glass in the main Niri session

This optional build runs [Niri 26.04](https://github.com/niri-wm/niri/tree/49fc6117fd6c043adaa2ead316b82db5ed735d36) with [Niri-glass](https://github.com/zaroutt/Niri-glass/tree/72ee16331994b43a9460b713b828a218a023a857). It is pinned to those revisions and will not pick up system package fixes automatically. The installer checks both archives, applies the patch locally and builds with Cargo's locked dependency versions. See the upstream repositories for their GPL license files.

## Before switching

Use the Fenestra shell from this checkout. If your Quickshell directory is already linked to this checkout, no relinking is needed. Otherwise follow the [shell installation instructions](../../README.md). Select Glass and enable blur. Keep your existing Niri config. No extra KDL rule is needed for the dedicated v2 lens surfaces. The older `fenestra-controlcenter-glass` lens remains supported for users of the first build; legacy Settings refraction uses a dark palette with light text.

You need a Rust toolchain, curl, tar, sha256sum, patch, and [Niri build dependencies](https://github.com/niri-wm/niri/blob/49fc6117fd6c043adaa2ead316b82db5ed735d36/docs/wiki/Getting-Started.md). Run as your desktop user. The enable command targets a standard systemd user unit running `niri --session` with the normal config path. To check how you log in, run `systemctl --user status niri.service`. A custom launcher can run `FENESTRA_NIRI_GLASS=1 ~/.local/lib/fenestra-niri/niri --session` directly after building, in place of its existing compositor command. Never launch a second main compositor inside your current session.

## Switch on the next login

From the checkout root, run

```sh
./integrations/niri/session.sh build && ./integrations/niri/session.sh enable
```

The build verifies the v2 capability marker, validates the optical-rule sample against the new binary and validates your default config before atomically installing it under your home directory. Enable adds a user override for niri.service and reloads the systemd unit definitions. It leaves the running compositor, system package, login manager, and config.kdl in place. Save your work and log out and back in. If Quickshell runs as an independent systemd service, give that service `Environment=FENESTRA_NIRI_GLASS=1` too. A shell spawned by Niri inherits the flag.

Check `systemctl --user status niri.service` for the local executable, and verify the **running** compositor rather than the on-disk executable:

```sh
niri msg --json version
```

The `compositor` value must end in ` [fenestra-liquid-glass-v2]`. Fenestra only enables v2 optics after receiving that marker from the current `NIRI_SOCKET` with the opt-in flag set. This intentionally rejects ordinary Niri, an unrelated compositor, and an older patched Niri even if the command-line client has been updated. `FENESTRA_NIRI_GLASS=0` or omitting the flag disables the native path.

With a supported floating panel open, `niri msg layers` should list an input-transparent `fenestra-liquid-glass-v2-r<N>` layer, with `<N>` its logical-pixel rounded-corner radius; it covers the actual rounded lens bounds only, not the full-screen input canvas. The compositor performs two blur passes, offset 1, no grain, low chromatic fringing and restricted edge refraction. Its non-xray path (`xray false`) samples the composed scene directly behind the lens, including real windows, without desktop capture. For complex union shapes (bar islands, dock strips, desktop widgets), the shell keeps its exact normal compositor blur region; that protocol does not preserve independent shape identities needed for per-shape optical refraction.

For an optional optical override in a nested test session, see [`lens-v2-test.kdl`](lens-v2-test.kdl); it targets one precise native namespace. Do **not** apply liquid-glass to full-screen `quickshell` layers or copy unsupported KDL into stock Niri. A stock parser will report `unexpected node liquid-glass`. Validate with the same binary that will run your session. Remove earlier experimental rules to see the defaults.

If you are already running the legacy Fenestra Niri build, you may update the Fenestra shell first: Settings keeps its explicit legacy lens, and other surfaces use normal compositor blur or material fallback. Run `build` separately for v2. Rebuilding the binary will not activate the new profile in the current running compositor; the capability is checked after the next login. No automatic compositor restart is performed.

## Revert

Run `./integrations/niri/session.sh disable` and log in again. If graphical login fails, use a text console such as Ctrl+Alt+F3 and run the same command from this checkout. It removes only the matching Fenestra override. Undo any custom launcher or separate Quickshell service changes you made manually.
