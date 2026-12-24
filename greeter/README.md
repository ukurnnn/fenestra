# Fenestra greeter

The optional greetd screen is separate from the desktop shell. It uses a
responsive Material-style sign-in panel with the local Fenestra palette, real
Wayland sessions and greetd's PAM conversation. It does not import user-session
QML or enable a second display manager automatically.

## Upgrade an installed greeter

From the updated repository, on your normal unlocked desktop:

```sh
./greeter/deploy.sh --install
```

This copies the current `launch.sh`, `shell.qml`, `sessions.py` and the existing
greeter polkit rule. It leaves the compositor, wallpaper and other greeter state
in place. Shell-only updates do not replace the system-wide greeter; use the
command above when updating it. The installer does not restart greetd or your
current login session; the new UI opens next time greetd launches the greeter.
Do not restart `greetd` from inside your active session to preview a change.
Keep your previous display manager or a working TTY available for recovery.

## Appearance and session options

- The optional palette file is `/var/lib/greeter/matugen-colors.json`, using the
  same JSON hex-color roles as Fenestra. It takes precedence over the greeter
  account's XDG cache/config paths. The built-in fallback does not require user
  home access. A palette loads once when the greeter opens.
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
