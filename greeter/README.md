# Fenestra greeter

The optional greetd screen is separate from the desktop shell. It uses a
responsive Fenestra sign-in panel with the local Fenestra palette, real
Wayland sessions and greetd's PAM conversation. It does not import user-session
QML or enable a second display manager automatically.

## Deploy the greeter

Use a trusted checkout as your desktop user. Keep a working TTY or your
previous display manager available until you have tested a new login. With
`greetd` and the `greeter` account and group already installed, run

```sh
./install.sh --greeter --dry-run
./install.sh --greeter
```

The preview reports **install**, **migrate**, **update** or **already current**.
It lists the destinations and SHA-256 of each file. The rule grants the
`greeter` account login1 reboot and power-off privileges, including with
multiple active sessions. Review it carefully on shared systems. Dry-run
never invokes sudo. If the desktop account cannot search `rules.d`, the plan
shows a required privileged check. The installer checks the expected rule
or its absence before applying any part of the plan and again at deployment.

### What can be upgraded

* A clean install requires both destinations to be absent.
* For older deployments the **whole** set of file names and SHA-256 hashes
  must match a known Fenestra layout. These include the 0.1–0.5 release
  layouts and Greeter 2.0. The directory and files must uniformly belong
  to `greeter:greeter` or `root:root`. The directory and launcher use 0755,
  other files 0644. The matching Polkit rule must be `root:root` 0644.
* New deployments are root-owned. The installer checks
  `/etc/xdg/quickshell/greeter/.fenestra-manifest.json` against all managed
  files and `/etc/polkit-1/rules.d/50-greeter.rules`. A repeat with identical
  contents verifies both paths and creates no backup.
* Unknown files, edited code, partial installs, links and unsafe parent
  directories block replacement and removal. Preserve local changes outside
  the managed tree and compare with a trusted release before retrying.
  Never delete a conflicting rule or change owners just to pass the check.
  Legacy in-tree wallpaper files also block migration. The supported
  location for personal images is `/var/lib/greeter/`.

The desktop process reads the reviewed bytes before sudo. The privileged
worker checks the destinations under a lock, stages both resources inside
the private `/etc/xdg/quickshell/.fenestra-greeter/` directory and publishes
each with a Linux atomic rename. Both destinations must share a filesystem
with support for `renameat2` exchange. There is a short interval between the
two renames. A handled failure reverses the completed moves, with the old
files and owners intact. A journal allows recovery after a process dies.
A successful change prints the backup name. Retain the checkout and backups.

The installer leaves PAM, display managers, the compositor, wallpaper,
palette and session state alone. The new screen appears the next time greetd
launches it. Do not restart greetd from your active session to preview a change.
Upgrading the desktop alone leaves the system Greeter in place.

## Recover from a TTY

1. Press **Ctrl+Alt+F3**, log in with your normal account and change to the
   trusted checkout. Inspect the backups, newest first. Privileged commands
   request sudo themselves.

   ```sh
   cd "$HOME/src/fenestra"    # adjust to your checkout
   ./greeter/deploy.sh --history
   ```

2. If the listing reports an interrupted transaction, first run

   ```sh
   ./greeter/deploy.sh --recover
   ./install.sh --greeter --dry-run
   ```

   Recovery checks the identities and contents on both sides of each move.
   It can be repeated after another interruption. If validation fails, leave
   the live paths, backups and `pending` intact for manual inspection. Do not
   force a restore over unexpected files.

3. To undo a **completed** deployment, use its actual backup name from
   `--history` in place of the example. This checks the current pair against
   that deployment, restores its predecessor and saves a new backup. Undo
   newer changes first. Undoing the first install removes both resources.
   Ensure you have another login method before doing so.

   ```sh
   ./greeter/deploy.sh --rollback backup-0123456789abcdef
   ./install.sh --greeter --dry-run
   ```

4. If login still fails, inspect `journalctl -u greetd -b` and
   `/var/lib/greeter/quickshell.log`. If you manually switched managers,
   restore your previous one from the TTY. For example, on a system where
   **SDDM was previously enabled** and is still installed, use
   `sudo systemctl disable greetd` and `sudo systemctl enable sddm`, then
   reboot when all sessions can safely end. Substitute your actual previous
   manager. No installer step changes these services.

For deliberate removal, arrange another login method first, then run
`./greeter/deploy.sh --uninstall`. It validates and backs up the same pair.
The desktop's `./install.sh --rollback fenestra-recovery-…` operates on the
user configuration only.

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
