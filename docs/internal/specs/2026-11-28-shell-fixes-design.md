# Shell fixes (2026-11-28) — design (pending approval)

## Intent

Five independent shell issues, in the user's order, one commit each:
MPRIS status with two sources, control-center tiles, dock hover zone,
dock settings (size slider + position), CPU/RAM popup. Keep changes minimal,
verify each item with `qmllint` and a running `qs` before committing.

## Goals

1. **MPRIS.** With two playing sources the bar shows a clear, correct state and the
   active source is identifiable; switching works from the bar and stays in sync
   with `PlayerPopup`.
2. **Tiles.** Every tile group inside control-center content pages fills its row
   evenly: equal widths, equal heights per group, one shared gap, no wide holes.
   The sidebar and unrelated UI stay untouched. The two top General groups and
   the six quick tiles may stretch slightly.
3. **Dock.** Reveal only from a narrow strip at the chosen bottom edge and from
   the dock surface itself; no reveal/click interception over the rest of the
   bottom area or windows.
4. **Dock settings.** Slider for icon size and a four-way edge selector persist
   in the same XDG config; repo defaults updated.
5. **Sysmon.** Minimal click popup with 60-second CPU/RAM sparklines and current
   values, styled like existing popups, refreshed at most once per second.

## Non-goals / anti-goals

- No sidebar edits (`ControlCenter.qml:1187-1245`), no bar layout/order changes,
  no launcher/weather/audio changes, no theme changes.
- No layout patches stacked on a bad edit: revert the page/file and redo cleanly.
- No new dependencies, no network calls, no per-frame animations for graphs.
- No edits to untracked runtime files (`dock-config.json`, `ui-style.json.bak-*`).

## Approaches considered

- **MPRIS: shared selection helper (chosen).** Extract the "which player wins"
  rule into one small JS module used by bar, popup and control center; keep the
  pin/selection in `PlayerPopup` and add a source chip in the bar. Alternative:
  duplicate pinning logic in each module — rejected, it is the current bug.
- **Tiles: uniform grid formula (chosen).** Per group: compute `cols` from a
  minimum tile width, `tileW = (width - (cols-1)*gap)/cols`, fixed `tileH`,
  `columnSpacing/rowSpacing = gap`, wrapper height = rows*tileH + gaps.
  Alternative: fixed-size tiles centered — rejected by the user; stretching the
  last row to different widths — rejected as uneven.
- **Dock: restricted input (chosen).** Narrow strip MouseArea + dock-area
  MouseArea with one shared `syncHover()` deferred via `Qt.callLater`, so the
  sibling enter/exit race cannot hide the dock. Alternative: one full-width
  MouseArea — current bug.
- **Dock settings: keep configVersion 1 (chosen).** New optional `position`
  field, missing means `bottom`; old configs keep working without migration.
  Alternative: bump schema version — would discard existing user settings.
- **Sysmon: Canvas sparklines (chosen).** Two small canvases repainted only when
  a new sample arrives; history arrays assigned whole (QML notification rule).

## Decisions (builder calls, stated for correction)

- Four positions are implemented. For `top` the strip and dock sit just below the
  bar so the top bar is never covered. Vertical edges use a `GridLayout` with
  `flow: TopToBottom`, `columns: 1`; drag reorder uses the same axis as layout.
- Click (not hover) opens the sysmon popup, avoiding accidental popups.
- `MprisModule` gets a `popup` property wired in `shell.qml`; the chip cycles
  sources only when more than one MPRIS source is present.
- Tests are structural/behavioural Python+Node assertions under `/tmp/opencode`,
  following the repo's previous TDD pattern; they are run red then green.

## Verification per item

Write failing assertion → run it red → minimal fix → run green →
`qmllint` touched QML files → restart `qs -p "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"`,
check `qs log` for errors and take a screenshot/pixel check → commit.

## Left to the builder

- Exact spacing/size constants within the existing per-page ranges.
- Mock MPRIS source for reproduction (local D-Bus only, no installed packages).
