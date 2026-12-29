# Shell diagnostics

Run `fenestra doctor` after installation or `./fenestra doctor` from a checkout. Add `--json` for the machine-readable report. The command reads the default XDG installation, package metadata on Arch, socket file types, known process names and the last update status. It never authenticates, connects to a socket, starts a program or uploads the report. Suggested commands are for manual review.

Exit status 1 indicates an installation, session, required-tool, settings or update problem. Optional features produce advice. A running process can belong to another display. A socket file alone cannot prove responsiveness. To check a specific instance yourself, run `qs list -p "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" --json --any-display`.

Open **Settings → Diagnostics**, or use `qs ipc call controlcenter open diagnostics`. Files and executable availability are checked once on entry and when you press **Check again**. Active compositor connection status and logical display geometry follow local events. Display scale is the Qt device-pixel ratio, not a physical DPI measurement. Nothing is uploaded or changed by the check.

From the repository these commands provide the same file and tool checks without needing the GUI:

```sh
python3 -B shell/tools/maintenance.py compositor  # environment selection, not a live IPC probe
python3 -B shell/tools/maintenance.py doctor
python3 -B shell/tools/maintenance.py doctor --json
```

The report describes the installation under `$XDG_CONFIG_HOME/quickshell` (`~/.config/quickshell` by default), which may differ from the source passed to `qs -p`. It lists whether known utilities are on PATH, not whether the associated services are running. Absent optional utilities are not themselves a failure. For known settings, **unset** means there is no override, **invalid** means the file is not a JSON object, and **unchecked** means it could not be read safely (including linked, non-regular or over-512-KiB files). A linked installation directory is supported. Profile contents, arbitrary filenames, logs, monitor serials, setting values and executable paths are not reported. This is a structure check, not full schema validation.

Safe mode explicitly disables Fenestra extension loading, automation rules and the shell update check. For the temporary Classic launch and atomic install rollback, see [update and rollback](FENESTRA-2.md#update-and-rollback). Rollback preserves the original text of a relative installation link. If an update process stops before exchanging the two trees, a new but incomplete stage is rejected as a recovery copy; if it stops just after exchange, the actual former installation can still be restored. This handles process interruptions, not storage failures or loss of the original linked checkout.

For a system login problem, see [Greeter recovery from a TTY](../greeter/README.md#recover-from-a-tty). From your trusted checkout, `./greeter/deploy.sh --history` lists completed backups and flags interrupted publication. Use `--recover` for a pending transaction or `--rollback NAME` for a completed deployment. Both operations cover the Greeter directory and its Polkit rule.

## Desktop dependencies

Run `./install.sh --print-deps` for the Arch package groups. `./install.sh --check` checks what the current session can find without starting services or refreshing package databases. The shell needs `qs` on PATH for its internal IPC and startup commands, plus Python 3.10+ and Git for maintenance. Optional tools are not all requirements, and not every computer has Bluetooth, microphone or DDC hardware.

| Feature | What to check in the session that launches Fenestra |
| --- | --- |
| Bluetooth | Arch ships `bluetoothctl` in [bluez-utils](https://archlinux.org/packages/extra/x86_64/bluez-utils/) and the system service in [bluez](https://archlinux.org/packages/extra/x86_64/bluez/). Check `systemctl status bluetooth.service`. If it is installed but stopped, start it yourself with `sudo systemctl start bluetooth.service` only if you want Bluetooth now. With BlueZ already running, check `bluetoothctl list` and `rfkill list bluetooth`; no controller is not a missing package. |
| Sound | The native mixer reads the PipeWire graph; it needs a session with devices, not an external mixer application. Inspect `wpctl status` (WirePlumber) and, on systemd, `systemctl --user status pipewire wireplumber`. Pulse-compatible headset metadata also uses `pactl` (libpulse); `pactl info` tests that compatibility layer only. Do not remove a working PulseAudio setup to fix an empty isolated test session. |
| Network, hardware | `nmcli` (NetworkManager), `nm-connection-editor` for the optional editor; `lspci` (pciutils) for GPU names; `sensors` (lm_sensors); backlight via brightnessctl/light or DDC/CI via ddcutil; powerprofilesctl needs python-gobject on Arch. A provider such as tuned-ppd is not replaced. |
| Capture, clipboard, themes | grim/slurp; wf-recorder **or** wl-screenrec; ffmpeg/ffprobe for previews. Clipboard history uses wl-copy, wl-paste and cliphist; the optional collector must be running. Matugen uses existing awww/swww wallpaper data or reads `$XDG_CONFIG_HOME/waypaper/config.ini` (default: `~/.config/waypaper/config.ini`) directly. Waypaper’s executable is neither required for this fallback nor installed for you. Python Pillow supports image helpers. |
| Wallpaper picker | `awww` **or** `swww` with a running daemon in the same Wayland session for applying images; optional `matugen` for palette preview. Shell checks inspect executable presence only, and neither install nor start the daemon. See [wallpaper picker](WALLPAPERS.md). |
| Extra desktop apps | `--apps` only: kitty, thunar and swayimg. Existing common terminals, file managers, viewers, and existing image/directory MIME handlers are kept. Nothing is launched or set as default. The Pacman update action needs `pacman`, `sudo` and a compatible terminal. When an existing terminal (such as Ghostty) is not one of its direct launchers (kitty, foot, alacritty, konsole, xterm), `--apps` offers `xdg-terminal-exec` rather than a second emulator. The selector needs a usable terminal desktop entry; Fenestra does not set the default. |

The **session lock** uses the `quickshell` PAM service. The read-only `lockPam` state reports `plausible`, `missing`, `invalid`, or `unreadable` from a bounded syntax check, not an authentication test. It never submits credentials or locks the session. See [PAM setup and recovery](CONFIGURATION.md#session-lock-and-pam). The **login greeter** is separate and needs `greetd`; neither is required to start the desktop shell. Media controls use native MPRIS, not `playerctl`.

Arch package installation uses `pacman -S --needed`. If core repository metadata cannot be read, setup stops before installing anything instead of misclassifying repository packages as AUR-only. Keep your system fully updated; do not use `pacman -Sy` by itself. Shell updates do not silently install newly added packages. The installer does not start audio services; fresh Arch audio packages can enable their user units through upstream package hooks.
