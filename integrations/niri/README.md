# Use Fenestra glass in the main Niri session

This optional build runs [Niri 26.04](https://github.com/niri-wm/niri/tree/49fc6117fd6c043adaa2ead316b82db5ed735d36) with [Niri-glass](https://github.com/zaroutt/Niri-glass/tree/72ee16331994b43a9460b713b828a218a023a857). It is pinned to those revisions and will not pick up system package fixes automatically. The installer checks both archives, applies the patch locally and builds with Cargo's locked dependency versions. See the upstream repositories for their GPL license files.

## Before switching

Use the Fenestra shell from this checkout. If your Quickshell directory is already linked to this checkout, no relinking is needed. Otherwise follow the [shell installation instructions](../../README.md). Select Glass, a dark palette with light text, and enable blur. Keep your existing Niri config. No extra KDL rule is needed.

You need a Rust toolchain, curl, tar, sha256sum, patch, and [Niri build dependencies](https://github.com/niri-wm/niri/blob/49fc6117fd6c043adaa2ead316b82db5ed735d36/docs/wiki/Getting-Started.md). Run as your desktop user. The enable command targets a standard systemd user unit running `niri --session` with the normal config path. To check how you log in, run `systemctl --user status niri.service`. A custom launcher can run `FENESTRA_NIRI_GLASS=1 ~/.local/lib/fenestra-niri/niri --session` directly after building, in place of its existing compositor command. Never launch a second main compositor inside your current session.

## Switch on the next login

From the checkout root, run

```sh
./integrations/niri/session.sh build && ./integrations/niri/session.sh enable
```

The build validates the default config before installing the binary under your home directory. Enable adds a user override for niri.service and reloads the systemd unit definitions. It leaves the running compositor, system package, login manager, and config.kdl in place. Save your work and log out and back in. If Quickshell runs as an independent systemd service, give that service `Environment=FENESTRA_NIRI_GLASS=1` too. A shell spawned by Niri inherits the flag.

Check `systemctl --user status niri.service` for the local executable. With Control Center open, `niri msg layers` should list `fenestra-controlcenter-glass`. Only this backing layer gets the special blur and refraction profile. Two passes with offset 1 preserve more texture than the stock global blur. The lens samples the scene behind it, including real windows. A matching liquid-glass rule overrides the built-in lens parameters. Remove earlier experimental rules to see the defaults.

## Revert

Run `./integrations/niri/session.sh disable` and log in again. If graphical login fails, use a text console such as Ctrl+Alt+F3 and run the same command from this checkout. It removes only the matching Fenestra override. Undo any custom launcher or separate Quickshell service changes you made manually.
