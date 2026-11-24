# Launcher: frecency loading and wider box

Date: 2026-11-24

## Intent
The launcher's top section is wrong again: apps the user actually launches do not
surface first. The launcher box is also too narrow.

## Root cause
`AppLauncher.qml` has `usageFileView` with `preload: false` and calls
`launcher.loadUsage()` (`usageFileView.reload()`) from `Component.onCompleted`.
In this Quickshell version that reload does not populate the FileView, so
`usageTimestamps` stays `{}`. `frecencyScore()` therefore always returns 0 and
`compareApps()` degrades to "running apps alphabetically, then the rest
alphabetically".

Evidence: a temporary instrumented copy showed `usageTimestamps === {}` while
`~/.local/state/quickshell/usage.json` contains entries for firefox, telegram,
Happ, Glassy Music, etc. With `preload: true` the same copy loaded all entries
and produced scores (Firefox 300, Telegram/Happ/Glassy 100).

## Goals
- Load usage history reliably at startup so frecency affects ranking again.
- Keep the established order: user-launched running apps first, then per-app
  usage history, then alphabetical.
- Make the launcher box noticeably wider.

## Non-goals / anti-goals
- No new ranking algorithm, no new data source, no changes to how apps are
  launched or how usage timestamps are recorded.
- Do not make the box wider than the screen.

## Constraints
- Quickshell FileView semantics: use `preload: true` for a file that must be
  ready at startup.
- Keep QML id/function scope rules from the quickshell-qml skill.
- Verify with `qmllint` and a live `qs -p` run.

## Approaches considered
1. Fix ranking only, keep width 420 — rejected: does not satisfy the width
   request.
2. Fix ranking + fixed width 560 — viable, but does not adapt to small screens.
3. Fix ranking + `width: Math.min(600, parent.width - 80)` — chosen. Gives 600px
   on the user's 1920x1080 display and stays inside smaller screens.

## Decision
Implement approach 3. Change `usageFileView` to `preload: true` so
`usageTimestamps` is populated, and change `launcherBox.width` from 420 to
`Math.min(600, parent.width - 80)`. No other ranking logic changes.

## Left to the implementer
- Small failing check before the edit: confirm that a fresh instance reports an
  empty usage object / zero frecency with the current code and non-empty after
  the change.
- Run `qmllint AppLauncher.qml`.
- Launch a temporary copy with `qs -p` and confirm no new QML errors and that the
  ranking shows the expected top apps.
