# Control Center tiles and standalone Obsidian style — design

## Goal

Rebuild the Control Center tile system from a clean revert of `681a262`, then add a separate solid **Obsidian** interface style without changing the existing Glass and Classic styles. Finish with the three deferred decisions: case-insensitive dock position, real bar-height offset for the top dock, keyboard navigation for dock position tiles, and an evidence-based call on the `AudioPopup.streamNodes` warning.

## Decisions

1. **Revert, not patch.** `git revert 681a262` is its own commit. The only conflict is `controlcenter/CCDockPage.qml` because `bc24917` replaced that page's old size tiles with a slider plus four edge tiles. The conflict is resolved by keeping the slider and edge tiles; only the still-applicable app-row hunk is reverted. General page is untouched by both commits.
2. **Shared tile vocabulary.** `controlcenter/CCTile.qml` owns background, 1 px border, radius, hover, active/focus colors, click handling and a two-line label. `controlcenter/CCTileGrid.qml` owns column math, spacing, row count and `implicitHeight`.
   - `minTileWidth` default `110`, `spacing` default `10`, `tileHeight` set by caller, `maxColumns` optional.
   - `columns = clamp(floor((width + spacing) / (minTileWidth + spacing)), 1, maxColumns || ∞)`.
   - `tileWidth = (width - (columns - 1) * spacing) / columns`; delegates get exactly this `Layout.preferredWidth` and `Layout.preferredHeight: tileHeight`, with no fill stretching.
   - Labels use `Text.Wrap`, `maximumLineCount: 2`, and `Text.ElideRight` only when the two-line budget is actually exceeded.
   - Grid is left-aligned. This is what makes Display brightness steps share the slider's left edge.
3. **Style semantics.** `Theme.qml` gains `uiStyle: "glass" | "classic" | "obsidian"` and version 3 of `ui-style.json`. `glassEnabled` remains the single effects gate used by all 16 `BackgroundEffect.blurRegion` sites and by `GlassSurface`; Obsidian sets it to `false`, so no new per-popup wiring is required.
   - Glass and Classic token expressions stay unchanged; every derived glass token gets an `obsidianActive ? solidToken : existingExpression` prefix.
   - Obsidian palette: near-black opaque `bg`/`surface`/`surface1`, light low-alpha 1 px borders, transparent highlights/glows/sheen/shadow, one common `uiRadius: 14`.
   - `Theme.emphasis(active, focused, hovered)` returns the current matugen accent for active/focused; in Obsidian a hover alone returns the neutral hover surface. Glass and Classic keep their current hover accent behavior.
4. **Migration.** v1/v2 files load every existing key unchanged and gain `uiStyle` exactly once. A legacy `glassPreset === "obsidian"` maps to the new Obsidian style (identity preserved); other v2 files map by `glassEnabled` to Glass or Classic. The removed preset id is rewritten to `balanced` only when it was actually `obsidian`. Repo default becomes version 3 with `uiStyle: "obsidian"`, preserving today's default near-black appearance as the new solid style. Existing runtime config is never edited by development tooling.
5. **Colors page.** The fourth glass-strength preset is removed. A third "Обсидиан" tile joins "Стекло" and "Классика" in "Стиль интерфейса". The whole glass tuning column (presets, opacity, tint, highlights, borders, sheen, blur) is hidden when `uiStyle !== "glass"`. Keyboard indices in `CCColorsPage.qml` and `ControlCenter.qml` shift by one and are updated in the same commit as the new tile.
6. **Deferred C items.**
   - `dock-config.js` normalizes with `trim().toLowerCase()`; anything outside the four ids becomes `bottom`.
   - `Dock.qml` uses `BarConfig.style === "full" ? 44 : 52` for `barOffset` instead of `56`.
   - Dock edge tiles enter `contentCount("dock")`, `activateFocused()` and arrow-key math in the **last** commit, after A and B.
   - The `AudioPopup` warning was investigated: `streamNodes()` is called at `AudioPopup.qml:725,733` but defined only in `ControlCenter.qml:433-444`; it breaks the app-mixer list and has no path to MPRIS selection (`MprisModule`, `PlayerPopup`, `player-selection.js` never reference it). Per instruction it is left unchanged and reported.

## Non-goals

- Sidebar (`ControlCenter.qml:1164-1250`) stays byte-identical until the final keyboard commit, and even then only the non-sidebar nav functions change.
- Existing Glass/Classic visuals, other pages' behavior not listed in the request, greeter, and runtime untracked config/backups are untouched.
- No pushes; all commits stay local on `master`.

## Verification standard

After every commit: run the relevant structural/behavioral test, `qmllint` touched QML, restart `qs -p "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"`, open the affected page/element, check `qs log` for new binding-loop/anchor/implicitWidth errors, and take `grim` screenshots where a visual change is involved. If a commit breaks the shell, revert that commit and redo it cleanly.
