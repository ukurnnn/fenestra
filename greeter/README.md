# Fenestra greeter

The optional greetd screen is separate from the desktop shell. It uses a
responsive Fenestra sign-in panel with the local Fenestra palette, real
Wayland sessions and greetd's PAM conversation. It does not import user-session
QML or enable a second display manager automatically.

## Deploy the greeter

Preview the destinations first. Installation requires an unused greeter directory
and rule path. For upgrades, review and back up your existing deployment separately.
Only remove a previous Fenestra deployment with `./greeter/deploy.sh --uninstall`
after checking the listed files and arranging a working secondary login.

```sh
./install.sh --greeter --dry-run
./install.sh --greeter
```

This copies the current `launch.sh`, `shell.qml`, `sessions.py`, palette reader, shared visual components and the existing
greeter polkit rule. It leaves the compositor, wallpaper and other greeter state
in place. Shell-only updates do not replace the system-wide greeter; use the
command above when updating it. The installer does not restart greetd or your
current login session; the new UI opens next time greetd launches the greeter.
Do not restart `greetd` from inside your active session to preview a change.
Keep your previous display manager or a working TTY available for recovery.

## Appearance and session options

### Follow the desktop palette (opt-in)

After deploying the updated greeter, run the following from the desktop
account whose theme should appear at the login screen, **without** an outer
`sudo`:

```sh
./greeter/deploy.sh --sync-theme
```

This one-time administrator-approved step assigns a dedicated shared data
directory to that account. Fenestra subsequently publishes only the committed
Matugen hex-color roles when the palette changes, including dark/light mode;
temporary theme previews and personal wallpaper paths are never exported.
The greeter reads the validated snapshot at its next launch. It cannot access
the desktop user's home and no privileged helper runs on theme changes.
The most recently opted-in account is the sole publisher for this login seat.
On a multi-user machine, only opt in with permission to choose the shared
login-screen colors. The wallpaper remains separate and unchanged.

Disable sharing at any time:

```sh
./greeter/deploy.sh --disable-theme-sync
```

The reader falls back to the existing optional palette
`/var/lib/greeter/matugen-colors.json`, then the **greeter account's** XDG
config/cache/default files, then its self-contained defaults. Invalid, stale
publisher-owned, oversized, symlinked or non-regular shared files are ignored.
Colors are bounded JSON data, not executable configuration, and text contrast
is checked independently by the greeter. Updating or enabling palette sharing
does not restart greetd or modify authentication.

### Follow desktop displays (separate opt-in)

With the updated files deployed, the desktop owner can authorize display
sharing using `./greeter/deploy.sh --sync-displays` from their graphical
session. This requires administrator approval once, independently of colors.
The publisher reads applied modes from Niri or Hyprland. The shell refreshes
the snapshot on start and geometry changes. After changing only the refresh
rate, run `./greeter/deploy.sh --refresh-displays` without sudo. Revoke with
`./greeter/deploy.sh --disable-display-sync`.

The snapshot under `/var/lib/fenestra-greeter-displays/shared` is bounded
JSON. Only connector names, pixel dimensions, integer millihertz, scale and
transform are accepted. For example, 164998 mHz becomes 164.998 Hz. The
login launcher generates temporary output rules for its own host. It never
copies user configuration, modelines, serial numbers, positions or disabled
outputs. Invalid snapshots are ignored. The compositor negotiates supported
modes and places outputs. Existing explicit Niri overrides take precedence.
The form moves to a remaining output if disconnected. A secondary screen
can request the form, clearing any typed response during transfer.

### Other appearance and session options

- Choose `GREETER_STYLE=glass` (default), `material` or `classic` in the
  login host environment. `GREETER_REDUCED_MOTION=1` disables the entrance and
  color transitions. Power actions still require a deliberate hold.
- The upper strip shows the current host keyboard layout, network link state
  and battery charge where available. Select the layout to cycle available
  keymaps. Missing providers do not block login. No Wi-Fi names are shown.
- Optional wallpaper: `wallpaper.jpg`, `.jpeg`, `.png` or `.webp` in
  `/var/lib/greeter/`. The matching filenames in
  `/etc/xdg/quickshell/greeter/` are supported for older installations. The
  greeter tints the wallpaper for legibility; it never changes the image.
- Russian is the default, as before. Set `GREETER_LANGUAGE=en` in the greetd
  launch environment for English. Dates follow the selected UI language.
- The session menu lists launchable system Wayland desktop entries; the last
  authenticated session is remembered. The **After login** selector passes
  `XKB_DEFAULT_LAYOUT` to the new session. It does not change the active login
  keyboard. Configure the greeter host's keyboard with `GREETER_KB_LAYOUT` and
  `GREETER_KB_OPTIONS` in `launch.sh`'s environment.
- Tab/Shift+Tab moves focus, Enter in the response field submits, and Escape
  cancels an active authentication conversation. Restart/power off still require
  holding a button. Password text is masked by default and cleared after submit.

The interface sends credentials only to the actual greetd service and neither
logs their length nor stores them. Additional PAM challenges require their own
response; a secret typed for the initial password is never forwarded to a
visible challenge. No local UI state can authenticate or launch a user session.
