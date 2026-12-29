# Multi-monitor layouts

Open **Settings → Layout Studio** and select a display by name or on the map. The map uses the compositor’s logical coordinates, including rotation, fractional scale and gaps between displays. Selecting a display leaves the Settings window where you opened it. The Bar, Dock and Widgets pages follow the same selection.

## Set up a second display

1. Select the second display. The tile shows its logical size and scale. Selection alone leaves the saved layout unchanged.
2. Under **Visibility**, switch on the parts you want there. Each display can have its own bar, dock, detached Dynamic Island, clock, system statistics and extension shelf. An idle detached island opens Layout Studio when clicked.
3. Choose a part to change its edge or appearance. Use the detailed editors for bar modules and order, dock pins and magnification, or widget size, style and grid. The desktop edit switch affects only the selected display. Passive widgets pass clicks through to the window underneath.
4. To start from an existing layout, select the source, then choose a destination under **Copy the entire layout from**. Copy replaces the destination layout. To transfer a single part, drag its marker to another display or use **Move to another display**. A move replaces that part on the destination and disables it on the source.

Drag a clock or statistics marker by its body to move it, or use a corner to resize it. The destination grid controls snapping. Drop a bar, dock or island near the desired edge. A drop in a gap or Escape cancels the gesture. Use Ctrl+Z to undo and Ctrl+Shift+Z or Ctrl+Y to redo within Studio. **Reset item** restores the selected placement. **Reset display profile** removes that display’s overrides.

The Dynamic Island bar style can show activities inline. A detached island takes over those activities on its display and can stay visible with the bar hidden. A shared countdown stays synchronized. Media, audio visualization, weather, network state and activity tracking use common services. The theme and font remain shared.

## Where windows open

A bar button, dock launcher or idle island opens its window on the display where you clicked, even if another display has keyboard focus. Feedback for an action stays with the initiating window. A bar popup closes if its display disappears. Under **Display for notifications and keyboard commands**, choose a fixed display or **Follow focus**. An unavailable target temporarily falls back to the focused display.

## Saved layouts and reconnection

Fenestra reads existing `bar-config.json`, `dock-config.json` and `widget-config.json` as defaults, including legacy connector preferences. With no overrides, the automatic bar uses the first screen and the automatic dock follows focus. Editing a part locally records its existing visibility on other displays. A single-display setup can opt in using **Customize display profile**.

The version 1 file `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/monitor-layouts.json` holds up to 64 profiles and an optional `targetId`. A unique model and serial identify a display across connectors. Missing or duplicate serials use the connector. Existing connector profiles keep their keys. Custom widget positions are stored as fractions of logical output dimensions. Fitting a widget to a smaller output leaves its saved size intact.

If the last visible instance of a part loses its display, the first available display temporarily shows one copy. An existing visible instance takes precedence. Parts explicitly disabled everywhere stay off. Reconnecting restores the saved assignment. Topology changes alone never rewrite the file.

Full settings backups and named profiles include these layouts. Theme-only exports omit them. If a running shell encounters unreadable or unsupported layout data it keeps the last valid settings and blocks writes until the file is repaired.

## Isolated verification

The dual-output checks use Quickshell, Sway, swaymsg, grim, dbus-daemon and a virtual pointer on a private Wayland display. Run as a non-root user from the repository root.

```sh
FENESTRA_TEST_IPC=1 python3 -B -m unittest discover -s tests -p test_multimonitor_ipc.py -v
```

Set `FENESTRA_TEST_DIAGNOSTICS` to an output directory to capture the first System Monitor and Layout Studio openings on both virtual displays. The tests use synthetic compositor metadata. Physical display identification, cable swaps and graphics drivers require separate hardware validation.
