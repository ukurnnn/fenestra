# Dock icons and drag reorder — short design (2026-11-25)

## Intent
The dock settings page lists app names with only a pin/unpin glyph; the user wants real app icons there. The dock itself shows icons in pin order; the user wants to reorder them by dragging directly in the dock. No questions requested.

## Goals
- Show each app's icon in the Control Center dock list, using the same resolution rule already used by `Dock.qml` and `AppLauncher.qml`: `entry.icon` (absolute path passed through, otherwise `Quickshell.iconPath(name, "application-x-executable")`) rendered with `IconImage`, with the existing glyph fallback when unavailable.
- Let a dock icon be dragged horizontally to a new position; persist the new order by reordering `pinnedApps` in `dock-config.json`.
- A short drag must still launch the app as before; only a drag past the threshold reorders.

## Non-goals
- No changes to `AppLauncher.qml`, launcher ranking, `usage.json`, bar config/style, niri, or the dock hover strip geometry.
- No changes to the dock config schema (v1) or the `enabled` compatibility field.
- No rewrite of runtime JSONs by verification; a real user drag may save `dock-config.json` through the existing `save()` path.

## Constraints / approaches
1. Icons via a shared QML singleton helper — rejected: adds a new registration and touches `qmldir` for two call sites; copy the six-line resolution block instead.
2. **Icons inline in `CCDockPage.qml` using `IconImage` + `Quickshell.iconPath` — chosen.** Verified pattern from `Dock.qml:133-174` and `AppLauncher.qml:653-693`.
3. Drag via `Qt Quick Drag` between DropAreas — rejected: introduces drop targets over a full-width transparent panel and risks stealing the hover strip; simple `MouseArea` drag with index math is enough for a horizontal row.

## Decisions
- `DockConfig.movePinnedApp(from, to)` maps resolved dock indices to positions in `pinnedApps`, splices the pin, assigns a **new** array (QML arrays do not notify on mutation), then calls the existing `save()`. Stale pins that resolve to no installed app keep their positions.
- `Dock.qml` delegate gets `drag.target`, `drag.axis: Drag.XAxis`, threshold 8 px; drop index is `Math.round(iconDelegate.x / (iconSize + spacing))`, clamped to the icon count. A `dragged` flag suppresses the click and a root `dragging` flag suppresses auto-hide during the drag.
- Verification: structural + behavior JS assertions, full-tree `qmllint`, isolated `qs` smoke, fast-forward delivery without push, fresh whole-branch review.
