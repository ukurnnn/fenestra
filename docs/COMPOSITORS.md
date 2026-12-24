# Running Fenestra on Niri or Hyprland

Fenestra runs in an existing Wayland session. Start it from that session's terminal with `qs` after installing, or try a checkout without installing: `qs -p "$PWD/shell/shell.qml"` from the repository root. Start only one instance. If you already use a user service to start it, don't add a second autostart.

## Autostart and shortcuts

- **Niri:** add `spawn-at-startup "qs"` to your config and merge the desired [Niri shortcuts](IPC.md#niri-example) into your existing `binds` block.
- **Hyprland (Lua config, 0.55+):** copy the [Fenestra snippet](../integrations/hyprland/fenestra.lua) next to your `hyprland.lua`, then add `require("fenestra")` to that file. Review its shortcuts first. If you use an older config format, don't paste Lua into it: configure your existing session to start `qs` and bind commands such as `qs ipc call launcher toggle` using its own syntax.
- **Wallpaper picker:** try `qs ipc call wallpaper toggle` before changing any shortcut. [Opt-in Super+W migration](WALLPAPERS.md#optional-superw-migration) works with either compositor; keep your existing daemon and original binding until you are satisfied.
- For a **custom config path**, use the same `qs -p …` at startup and before `ipc` in your shortcuts. The installer does not edit your compositor config.

## How the backend is chosen

Fenestra uses the environment of the process that launches Quickshell, not the list of installed packages. When `XDG_CURRENT_DESKTOP` identifies Niri or Hyprland, the matching session must also provide its IPC details:

| Session | Required environment |
| --- | --- |
| Niri | An absolute `NIRI_SOCKET` supplied by the session |
| Hyprland | `HYPRLAND_INSTANCE_SIGNATURE` and an absolute `XDG_RUNTIME_DIR` containing the session's Hyprland sockets |

Without a desktop label, a single unambiguous backend can still be selected. A conflicting label, ambiguous session or missing connection does not authorize window operations. Launch from a terminal **inside** the intended desktop, especially after switching compositors. Do not copy socket paths or instance signatures between sessions or put them in dotfiles.

Run `python3 -B shell/tools/maintenance.py compositor` from the checkout to print `niri`, `hyprland` or `unknown`. This and `./install.sh --check` inspect the environment without contacting a compositor; they do not prove a socket is live. In the shell, open **Settings → Diagnostics** to check the live connection. With an unknown/disconnected backend the shell can still show its panels, launcher apps and settings; workspaces, window actions and rules that need window focus have no live data. This reduced mode is not full support for a third compositor.

## What carries over

- **Bar, dock, themes and shortcuts:** same Fenestra settings and [IPC commands](IPC.md). Workspaces, overview, window search and dock window cycling use the active backend. Shortcuts belong to the compositor, not the theme.
- **Window sessions:** a [saved placement](PROFILES-SESSIONS.md) is not transferable between Niri and Hyprland. Preview moves before applying; no applications are launched to reconstruct missing windows.
- **Screenshots and recording:** see the [capture requirements](CAPTURE-AUDIO.md). A focused-window request must not silently become a full-screen capture.
- **Glass:** Glass, Material UI and Classic do not require a patch. Compositor blur and Fenestra's own shader highlights are separate. [Live refraction of other windows](CONFIGURATION.md#optional-control-center-refraction) needs the optional Niri patch; it is not provided by the Hyprland backend.
- **Greeter:** normal install does not need `greetd`. The [optional greeter](../README.md#-greeter-optional) runs separately from the desktop session chosen at login.

User configuration stays under `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell`. No source path, keybinding or settings file needs your Linux login spelled out. Use `$HOME` or an XDG variable for personal paths and quote paths in shell commands.

See the [real-compositor checks and Hyprland screenshots](COMPOSITOR-VALIDATION.md) for the tested versions and coverage.

## Popup focus

Small bar popups receive pointer input only inside their visible card. Click another
bar button or an application directly; there is no fullscreen dismissal shield.
Opening a popup briefly requests keyboard focus and then returns to the
compositor's on-demand focus policy. Some compositors, including Niri, may restore
the previous application's keyboard focus during this handoff. If the clipboard
search shows “Click to search…”, click the field once before typing. Escape closes
a popup after it has keyboard focus.
