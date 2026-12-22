# Where the status bar and dock appear

Fenestra runs **one status bar and one dock**. Put them on the same display or on different displays. This is placement of real layer surfaces, not mirroring the bar onto every monitor. Workspaces, pinned apps, bar modules, style and theme remain shared.

1. Open **Control Center → Bar → Display on monitor** (or **Dock → Display on monitor**).
2. Pick the connector shown by your compositor, such as `eDP-1` or `DP-2`. **Auto** uses the first available Quickshell screen for the bar and follows the focused output reported by Niri or Hyprland for the dock when available. The two choices are independent.
3. Enable **Monitor profile** to save the **edge and visibility** for the *currently displayed* output. On the dock, **icon size** is also local. Without a local profile these controls change the shared defaults. Disabling **Monitor profile** removes that connector's overrides and returns it to the shared defaults.
4. Use **Layout Studio** to preview a connected output. A bar/dock on a different monitor is not drawn on this diagram or counted in the desktop widgets' edge margins.

If the preferred display is unplugged, the panel temporarily moves to a live display and uses that output's own settings. The picker names the missing connector and the temporary display. Reconnecting the original connector restores its location without changing the saved preference. A saved hidden bar is really unmapped; the regular Control Center keyboard shortcut still works.

### Persistence

`bar-config.json` and `dock-config.json` each accept `preferredOutput` (an exact connector name, or `""` for Auto) and `outputProfiles` (overrides keyed by connector name). The global `enabled`, `position` and dock `iconSize` remain the defaults. Older configs without these fields retain their original settings. The settings backup/import and profiles preserve valid overrides; no changes to the compositor or wallpapers are required. If a cable is moved to another connector, choose that connector explicitly.

### Validation scope

The real Quickshell shell was exercised on two outputs in a private headless Sway compositor, one at 1× and one at 1.5×. The integration test opens the actual Control Center tiles, checks geometry and displayed pixels on each output, toggles visibility, disables/re-enables each output in turn, restarts Fenestra and checks the restored profile. In a separate nested Niri 26.04 session, the normal four-edge bar/dock regressions ran on its single virtual `winit` output. This is not a physical cable, EDID, graphics driver or power-cycle test.

To rerun the dual-output check with `qs`, `sway`, `swaymsg`, `grim` and `dbus-daemon` installed, as a non-root user:

```sh
FENESTRA_TEST_IPC=1 python3 -B -m unittest discover -s tests -p test_monitor_placement_ipc.py -v
```

The test creates its own Wayland sockets, compositor, D-Bus and temporary settings; it does not operate on a running desktop.
