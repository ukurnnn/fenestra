# Bar frames and bottom dock — design (2026-11-25)

## Intent

Two independent pieces of work requested together:

1. In `islands` bar style, the clock/calendar island and the music island have no visible outline, unlike every other island. Restore it without touching their popups.
2. Add a rough but usable bottom dock with pinned application icons and a marker for running apps, plus a dedicated settings page in the control center.

## Approaches

- **Dock as separate `Dock.qml` + `DockConfig.qml` (chosen).** Isolated component and versioned JSON config; the launcher and its ranking/frecency code stay untouched. Cost: a second small `DesktopEntries` scan and a second `niri msg --json windows` poller.
- **Dock inline in `shell.qml` (rejected).** Fewer files, but `shell.qml` already owns the bar and all blur regions; the settings page would still need its own component, so this saves little and makes future edits riskier.
- **Share one app list with `AppLauncher` (rejected).** Would require refactoring launcher code that the user explicitly forbids changing.

## Goals

### 1. Bar frames

- `shell.qml`: set `borderWidth: BarConfig.style === "islands" ? 1 : 0` on `mprisIsland` (line ~234) and `centerIsland` (line ~278), matching `wsIsland`, `powerIsland`, `trayIsland`, `netIsland`, `layoutIsland`, `sysIsland`, and `volIsland`.
- Change no other property on those islands. Do not modify `CalendarPopup.qml`, `PlayerPopup.qml`, module order, island geometry, or the bar blur regions.

### 2. Dock runtime

- New `Dock.qml`: a `PanelWindow` anchored to the bottom edge, with `exclusiveZone` equal to its height so ordinary windows do not cover it. Layer policy follows the existing bar (no new explicit layer override).
- Hidden when `DockConfig.enabled === false`; no dock window content is visible then.
- Builder call: also hidden when `enabled === true` but no pinned entry resolves to an installed application. It reserves no `exclusiveZone` in that state, and the settings page shows a hint to pin an app. This avoids reserving screen space for an empty strip.
- Surface uses `GlassSurface` with the current tokens. If a blur region is added, it is gated by `Theme.glassEnabled && Theme.glassBlur && DockConfig.enabled && <surface>.visible`, following the bar pattern.
- Height: `iconSize + 16`; default `iconSize: 36`.
- Icons come from `DesktopEntries.applications.values`, filtered by `noDisplay`, using `Quickshell.iconPath(entry.icon || "", "application-x-executable")` and `IconImage`, matching `AppLauncher.qml:654-677`. Only entries whose id appears in `pinnedApps` are shown.
- Clicking an icon calls `entry.execute()` — the same call the launcher uses. No new IPC target; no focus-stealing or window activation is part of this change.
- A small dot under an icon marks "running". Running ids are collected by a dedicated `Process` polling `niri msg --json windows` every 10 s, normalizing `app_id` by stripping `.desktop` (the same normalization idea as the launcher, implemented independently). A failed parse leaves the previous set intact.
- Dock icons must not change launcher ranking, frecency, `usage.json`, or the launcher's `runningApps` state.

### 3. Configuration

- New `DockConfig.qml`: `pragma Singleton` in the style of `Theme.qml`, with `FileView` + `JSON.parse` and a save function following `Theme.qml`'s write pattern.
- Runtime path: `${XDG_CONFIG_HOME}/quickshell/dock-config.json` (or `~/.config/quickshell/...` fallback). Default path: `dock-config.default.json` in the repo.
- Schema, version 1:
  - `configVersion: 1`
  - `enabled: false` — default off, so the current layout does not change until the user opts in.
  - `iconSize: 36` — clamped to 24–56.
  - `pinnedApps: []` — array of `.desktop` entry ids.
- Missing or corrupt runtime file: use the default values in memory; do not overwrite the runtime file on load failure. Writes happen only when the user changes a setting in the control center.
- New `dock-config.default.json` containing exactly the schema above with the default values.

### 4. Control center page

- New `DockSettings.qml` component holding the page UI, loaded from `ControlCenter.qml` via a `Loader` visible when `currentPage === "dock"`, so `ControlCenter.qml` does not grow a large inline block.
- Add `{ id: "dock", icon: "󰅒", label: "Док" }` to `root.pages`, placed after `"bar"`.
- Add `contentCount("dock")` = `2 + Math.min(8, DockConfig.availableApps.length)`; `activateFocused` branch: index 0 toggles `enabled`, index 1 cycles `iconSize` through 28/36/44, indices ≥ 2 toggle the pin for the corresponding app in the first eight available apps.
- UI provides: enable/disable switch, icon-size selector, and a list of up to eight applications with pin/unpin state. All changes call the `DockConfig` save function immediately.
- Builder call: `DockConfig.availableApps` is the union of pinned entries (first, in pin order) and all non-hidden `DesktopEntries.applications` sorted by name. `contentCount("dock")` uses its length; indices ≥ 2 map to the first eight items of that same list. This guarantees every pinned app is reachable in the settings UI and can be unpinned.
- Existing page navigation, keyboard handling, and IPC targets must keep working; adding the page must not reorder or rename existing pages.

## Non-goals / anti-goals

- No changes to launcher ranking, frequency, IPC, or `usage.json`.
- No changes to calendar/player popups — only the two bar islands.
- No changes to bar module order, geometry, or blur regions.
- No changes to runtime `ui-style.json` or any pre-existing runtime config; `dock-config.json` is a new file owned by this feature.
- No side dock, no drag-to-reorder, no window focus/activation, no autohide.
- No push; local fast-forward into the live `~/.config/quickshell` `master` only if the user asks for delivery.

## Constraints

- Qt Quick / Quickshell QML, existing `GlassSurface` and `Theme` tokens.
- Config version 1; invalid values clamp rather than error.
- Structural assertions plus isolated `qs` smoke runs are the verification pattern used in this repo; visual sign-off stays with the user after restart.
- Full-tree `qmllint` baseline: 0 errors, 956 warnings.

## Left to the builder

- Exact visual spacing of the dock strip and icon padding, as long as height stays `iconSize + 16`.
- Whether the running marker is a dot or a thin underline, as long as it is visible only for running apps.
- Small keyboard-navigation adjustments in `ControlCenter.qml` if the new page needs them, provided existing pages behave identically.
