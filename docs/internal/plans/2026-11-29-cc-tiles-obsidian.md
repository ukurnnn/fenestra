# Control Center Tiles and Obsidian Style Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the broken Control Center tile layouts with shared `CCTile`/`CCTileGrid` components, add a standalone solid Obsidian style, and finish the deferred dock/audio decisions with one verified commit per requested item.

**Architecture:** A clean `git revert 681a262` removes the old scattered formulas; a shared grid computes columns/width from available width and a shared tile owns visuals. `Theme.qml` gains an explicit `uiStyle` whose Obsidian branch reuses the existing `glassEnabled === false` gates, so all popups and surfaces become solid without per-popup rewrites. Dock helpers stay in JS and are verified with QML harnesses.

**Tech Stack:** Quickshell QML, Qt Quick Layouts, QML singleton `Theme`, JS helpers, XDG JSON config, `qmllint`, `qs log`, `grim`.

**Spec:** `docs/superpowers/specs/2026-11-29-cc-tiles-obsidian-design.md`

## Global Constraints

- Work directly in `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell` on local `master`; no branch, no push.
- Every commit message is English. One requested point = one commit; the preparatory revert, shared components and docs are separate commits.
- Sidebar block `ControlCenter.qml:1164-1250` stays byte-identical in every task except Task 14.
- `minTileWidth ≈ 110`, default `spacing: 10`, `tileWidth = (width - (columns - 1) * spacing) / columns`; no `Layout.fillWidth` on tiles.
- `uiStyle` values are exactly `glass`, `classic`, `obsidian`; `uiStyleVersion` becomes `3`.
- Top dock offset is `44` for `BarConfig.style === "full"`, otherwise `52`; dock position accepts trimmed lowercase `bottom|left|right|top`, otherwise `bottom`.
- After every task: run the named test first RED, implement, run GREEN + full existing suite, `qmllint`, restart the shell, inspect `qs log` for new binding-loop/anchor/implicitWidth warnings, take `grim` when visual.
- Untracked runtime files (`dock-config.json`, `ui-style.json.bak-*`) are never edited by hand or committed.

## Review Focus

| Risk | Pinned test |
|---|---|
| Narrow panel (e.g. 360 px) and wide panel (860 px) must not produce negative widths, gaps or unequal tile heights | `cctiles-assert.py` checks clamp math and delegate bindings; QML harness dumps geometry at both widths (Tasks 2-7) |
| Legacy v2 `ui-style.json` with custom slider values and `glassPreset: ""` must keep every value | `theme-assert.py` migration cases in Task 13 |
| Obsidian must not activate any of the 16 blur regions or glass sliders | `theme-assert.py` checks `glassEnabled === false`, `uiStyle !== "glass"` gating and blur guard expressions (Task 13) |
| Long Russian captions must wrap to two lines without clipping; elide only in the extreme case | `cctiles-assert.py` checks `wrapMode: Text.Wrap`, `maximumLineCount: 2`, no fixed narrow `width` (Tasks 2-7) |
| New third style tile and four dock position tiles must have matching counts, activation and arrow indices | `cc-nav-assert.py` in Tasks 10 and 14 |

---

### Task 0: Design and plan documents

**Files:** Create `docs/superpowers/specs/2026-11-29-cc-tiles-obsidian-design.md`, `docs/superpowers/plans/2026-11-29-cc-tiles-obsidian.md`

- [ ] **Step 1:** Write both documents from the approved design and this plan.
- [ ] **Step 2:** Self-review spec coverage, type consistency and Review Focus; fix inline.
- [ ] **Step 3:** Commit: `docs: add CC tiles and obsidian design and plan`.

### Task 1: Revert old tile commit

**Files:** Revert all 10 files from `681a262`; conflict resolution only in `controlcenter/CCDockPage.qml`.

- [ ] **Step 1: Write failing test** `/tmp/opencode/cctiles-revert-assert.py`: assert current files still contain `columnSpacing: gap` formula and `minTileW`, and that `CCDockPage.qml` still has the slider from `bc24917`. Expected FAIL on the formula assertions.
- [ ] **Step 2:** Run `git revert 681a262`; resolve only `CCDockPage.qml` by keeping the size slider and edge-position tiles and reverting the still-applicable app-row hunk. Expected commit message `revert(cc): restore previous tile layouts`.
- [ ] **Step 3:** Run test → PASS; `qmllint` all touched QML; restart shell, inspect log, screenshot quick toggles and Bar page.
- [ ] **Step 4:** Commit the resolved revert if `git revert` did not auto-commit.

**Interfaces:** Produces a clean base where no page uses the old distributed-spacing formula, but `CCDockPage.qml` still has `Slider` + `posTiles`.

### Task 2: Shared tile and grid components

**Files:** Create `controlcenter/CCTile.qml`, `controlcenter/CCTileGrid.qml`; modify `qmldir` and `ControlCenter.qml:1297-1313` (quick-toggle wrapper only, never the sidebar).

**Interfaces:**
- `CCTile`: `text`, `subtext`, `icon`, `active`, `keyboardFocused`, `click()` signal; caller sets `width`/`height` from the grid.
- `CCTileGrid`: `model`, `tileDelegate`, `minTileWidth` (default 110), `tileHeight`, `spacing` (default 10), `maxColumns` (0 = unlimited), readonly `columns`, `tileWidth`, `rows`, implicit `height`; `tileDelegate` receives `width: grid.tileWidth`, `height: grid.tileHeight`.

- [ ] **Step 1:** Write failing `/tmp/opencode/cctiles-assert.py` asserting both files exist, grid exposes the exact column/width expressions, tile has `Text.Wrap`/`maximumLineCount: 2` and no `Layout.fillWidth`, and `ControlCenter.qml` quick-toggle wrapper reserves `quickGrid.implicitHeight` instead of hardcoded rows. Expected FAIL (files missing).
- [ ] **Step 2:** Implement `CCTileGrid` as `GridLayout` with `Repeater`, clamped columns and `columnSpacing/rowSpacing: spacing`; implement `CCTile` with unified background/border/hover/active/focus colors using the existing theme tokens and a two-line label. Rewire the six quick toggles to `CCTileGrid` and bind the wrapper height to its real `implicitHeight`.
- [ ] **Step 3:** Run test → PASS; `qmllint` both files and `ControlCenter.qml`; restart shell, screenshot quick toggles, verify page content begins below them and there are no new log warnings.
- [ ] **Step 4:** Commit `feat(cc): add reusable tile and grid components`.

### Task 3: Display page

**Files:** Modify `controlcenter/CCDisplayPage.qml`.

- [ ] **Step 1:** Extend `/tmp/opencode/cctiles-assert.py` with Display assertions: page imports/uses `CCTileGrid`, brightness step grid `minTileWidth: 110`, no old `stepTiles.tileW` formula, slider wrapper and grid share the same parent margins. Expected FAIL.
- [ ] **Step 2:** Replace the step grid and five delegates with `CCTileGrid` + `CCTile`; keep `[0,25,50,75,100]`, click behavior and left alignment unchanged.
- [ ] **Step 3:** Run test → PASS; `qmllint`; restart shell, open Display, screenshot, verify step row starts at the slider's left edge and no log warnings.
- [ ] **Step 4:** Commit `style(controlcenter): rebuild display tiles`.

### Task 4: Bar page

**Files:** Modify `controlcenter/CCBarPage.qml`.

- [ ] **Step 1:** Extend assert with Bar checks: all three style tiles present including text `"Островки"`, `kbdFocusIndex === 0` preserved, `setStyle("islands")` preserved, presets/sections use `CCTileGrid`. Expected FAIL.
- [ ] **Step 2:** Migrate style, preset and section grids; preserve 3D labels, save button and keyboard bindings.
- [ ] **Step 3:** Run test → PASS; `qmllint`; restart shell, open Bar, screenshot, confirm three style tiles and no overlap.
- [ ] **Step 4:** Commit `style(controlcenter): rebuild bar tiles`.

### Task 5: Colors page

**Files:** Modify `controlcenter/CCColorsPage.qml`.

- [ ] **Step 1:** Extend assert with Colors checks: all six grid groups use `CCTileGrid`; no fixed `width: 102/73/113` label widths or `parent.width - N`; `Flickable.contentHeight` still binds to column `implicitHeight`. Expected FAIL.
- [ ] **Step 2:** Migrate the six groups, letting labels wrap in two lines; preserve current 2-style keyboard indices and all click handlers.
- [ ] **Step 3:** Run test → PASS; `qmllint`; restart shell, open Colors, screenshot and verify no row is clipped under the sidebar.
- [ ] **Step 4:** Commit `style(controlcenter): rebuild colors tiles`.

### Task 6: Dock page

**Files:** Modify `controlcenter/CCDockPage.qml`.

- [ ] **Step 1:** Extend assert with Dock checks: size slider still `from: 24; to: 56; stepSize: 2`, four edge tiles use `CCTileGrid`, app rows keep `appCol` as direct children in display order. Expected FAIL.
- [ ] **Step 2:** Migrate only the edge-position grid to `CCTileGrid`, leaving the slider and app row mechanics intact.
- [ ] **Step 3:** Run test → PASS; `qmllint`; restart shell, open Dock page, screenshot, verify slider and four tiles without overlap.
- [ ] **Step 4:** Commit `style(controlcenter): rebuild dock tiles`.

### Task 7: General page

**Files:** Modify `controlcenter/CCGeneralPage.qml`.

- [ ] **Step 1:** Extend assert with General checks: quick actions and quick flows use `CCTileGrid`; status/stats/hardware rows unchanged; keyboard indices 0..8 preserved. Expected FAIL.
- [ ] **Step 2:** Replace the two grids with `CCTileGrid`, keeping the compact/row layout switch driven by `tileWidth < 150` only if still needed.
- [ ] **Step 3:** Run test → PASS; `qmllint`; restart shell, open General, screenshot, verify no log warnings.
- [ ] **Step 4:** Commit `style(controlcenter): rebuild general tiles`.

### Task 8: Remove Obsidian glass preset

**Files:** Modify `Theme.qml`, `controlcenter/CCColorsPage.qml`, `GlassSurface.qml`; do **not** rewrite runtime config.

- [ ] **Step 1:** Write failing `/tmp/opencode/theme-assert.py` check that no `obsidian` id remains in `glassPresetRep.model` or `applyGlassPreset`. Expected FAIL.
- [ ] **Step 2:** Remove the fourth preset entry, remove `applyGlassPreset("obsidian")` and the four `glassPreset === "obsidian"` hacks in `GlassSurface.qml`; keep unknown ids falling back to `balanced` without saving.
- [ ] **Step 3:** Run check → PASS; `qmllint`; restart shell, open Colors, screenshot three remaining strength presets; verify no config rewrite.
- [ ] **Step 4:** Commit `refactor(theme): remove obsidian glass preset`.

### Task 9: Standalone Obsidian style

**Files:** Modify `Theme.qml`, `controlcenter/CCColorsPage.qml`, `ControlCenter.qml`.

**Interfaces:** Produces `Theme.uiStyle`, `Theme.obsidianActive`, `Theme.setUiStyle(id)` and `Theme.emphasis(active, focused, hovered)`; `CCColorsPage` uses index 2 for Obsidian, dynamic preset 3, wallpaper toggle 4, dark presets `index + 5`, light presets `index + 5 + dark.length`.

- [ ] **Step 1:** Extend `theme-assert.py` with style checks: three UI tiles, active bindings use `uiStyle`, `colorsItemCount() === 4 + dark + light`, `activateFocused` handles index 2 via `setUiStyle("obsidian")`. Expected FAIL.
- [ ] **Step 2:** Add the style property, derived `glassEnabled` and `obsidianActive`, Obsidian-first token branches, setter and `emphasis()`; route `CCTile` highlight logic through `Theme.emphasis()`; add the third tile and shift keyboard indices.
- [ ] **Step 3:** Run check + `cc-nav-assert.py` → PASS; `qmllint`; restart shell, open Colors, click Obsidian, screenshot; verify no blur and no new warnings.
- [ ] **Step 4:** Commit `feat(theme): add obsidian interface style`.

### Task 10: Solid Obsidian surfaces

**Files:** Modify `GlassSurface.qml`, `Theme.qml`, `NotificationCenter.qml`, `NotificationModule.qml`, and hover-accent call sites found by grep.

- [ ] **Step 1:** Extend `theme-assert.py`: `uiRadius: 14` exists, `GlassSurface` uses it in Obsidian, `NotificationCenter` no longer hardcodes `#313244/#cdd6f4/#89b4fa`, and no hover-only `Theme.accent` remains outside `Theme.emphasis` in the listed surface files. Expected FAIL.
- [ ] **Step 2:** Add `uiRadius` and `effectiveRadius`; route hover accents through `Theme.emphasis`; replace notification hardcoded colors with theme tokens. Do not change Glass/Classic expressions.
- [ ] **Step 3:** Run check → PASS; `qmllint` all touched files; restart shell, screenshot bar, dock, CC, launcher, clipboard, OSD, notifications, power menu in Obsidian and confirm solid surfaces.
- [ ] **Step 4:** Commit `feat(ui): apply solid obsidian surfaces`.

### Task 11: Hide glass tuning in Obsidian

**Files:** Modify `controlcenter/CCColorsPage.qml`.

- [ ] **Step 1:** Extend `theme-assert.py`: glass tuning column visible only for `uiStyle === "glass"`, and all four sliders plus sheen/blur toggles are inside it. Expected FAIL.
- [ ] **Step 2:** Change the single `visible` binding from `Theme.glassEnabled` to `Theme.uiStyle === "glass"`; keep Classic behavior for the style tiles.
- [ ] **Step 3:** Run check → PASS; `qmllint`; restart shell, select Obsidian, open Colors, screenshot and verify sliders are gone; select Glass and verify they return.
- [ ] **Step 4:** Commit `feat(controlcenter): hide glass tuning in obsidian`.

### Task 12: Persist uiStyle and migrate config

**Files:** Modify `Theme.qml`, `ui-style.default.json`, `README.md`.

- [ ] **Step 1:** Extend `theme-assert.py` with migration cases in isolated `XDG_CONFIG_HOME`: v2 `obsidian`, v2 `""` + `glassEnabled:false`, v2 `balanced`, v1 missing version, v3 each style. Assert every existing numeric key is unchanged, `uiStyle` is added, version is 3, and runtime config is rewritten at most once. Expected FAIL.
- [ ] **Step 2:** Bump `uiStyleVersion` to 3, read/write `uiStyle`, implement migration mapping, update default JSON to `uiStyle: "obsidian"`, document the field.
- [ ] **Step 3:** Run check → PASS; `python3 -m json.tool ui-style.default.json`; `qmllint`; restart shell, switch style twice, confirm `ui-style.json` round-trip and unchanged user runtime file during development.
- [ ] **Step 4:** Commit `feat(theme): persist ui style with v3 migration`.

### Task 13: Dock position normalization

**Files:** Modify `dock-config.js`, `/tmp/opencode/dock-config.test.js`.

- [ ] **Step 1:** Add assertions: `" TOP "`, `"Left"`, `"\tright\n"` normalize to the canonical ids; `"sideways"`, `null`, `42` → `bottom`. Expected FAIL.
- [ ] **Step 2:** Change `normalizePosition` to `String(value == null ? "" : value).trim().toLowerCase()` plus the existing whitelist.
- [ ] **Step 3:** Run test → PASS, plus existing `tiles-assert.py`/`dock-assert.py` and full suite; `qmllint`; restart shell, verify log and config round-trip in isolated XDG home.
- [ ] **Step 4:** Commit `fix(dock): normalize position case and whitespace`.

### Task 14: Real bar-height dock offset

**Files:** Modify `Dock.qml`; add `/tmp/opencode/dock-baroffset/shell.qml` harness.

- [ ] **Step 1:** Write a QML harness that sets `BarConfig.style` to `"full"` and `"islands"` via isolated config, reveals top dock and logs strip `y`; assert `y === 44` and `y === 52`. Expected FAIL with fixed `56`.
- [ ] **Step 2:** Change `barOffset` to `topEdge ? (BarConfig.style === "full" ? 44 : 52) : 0`.
- [ ] **Step 3:** Run harness → PASS; `qmllint`; restart shell with the live style, screenshot top dock or verify geometry, check log.
- [ ] **Step 4:** Commit `fix(dock): derive top offset from bar height`.

### Task 15: Keyboard navigation for dock positions — LAST

**Files:** Modify `ControlCenter.qml` (`contentCount`, `clampContentFocus`, `activateFocused`, arrow-key math), `controlcenter/CCDockPage.qml` focus bindings.

**Interfaces:** `contentCount("dock") === 5 + availableApps.length`; index 0 = size slider, 1..4 = bottom/left/right/top, apps start at 5.

- [ ] **Step 1:** Write failing `/tmp/opencode/cc-nav-assert.py`: counts, activation calls and highlight bindings match those indices; sidebar block unchanged from HEAD.
- [ ] **Step 2:** Update the dock branch in `contentCount`, `activateFocused`, arrow-key modulo (5 control tiles), and add `kbdFocused` bindings to the four edge tiles.
- [ ] **Step 3:** Run check → PASS; `qmllint`; restart shell, open Dock page, tab/arrow through slider and four tiles, screenshot focused tile, check log.
- [ ] **Step 4:** Commit `feat(controlcenter): add keyboard nav for dock positions`.

### Task 16: AudioPopup warning decision — no code commit

**Files:** None.

- [ ] **Step 1:** Re-read `AudioPopup.qml:704-733`, `ControlCenter.qml:433-458`, `MprisModule.qml`, `PlayerPopup.qml`, `player-selection.js` and current `qs log`; confirm no data path to MPRIS selection.
- [ ] **Step 2:** Record the evidence in the final report only. Per user decision, do not modify `AudioPopup.qml` and do not create a fix commit.

## Final Verification

- Run every test from Tasks 1-15 in one command and record all exit codes and output.
- Run `qmllint` on all tracked QML plus new components and popups; expect zero `ERROR` lines.
- Confirm the live `qs -p "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"` process and grep new log warnings excluding the known `AudioPopup.streamNodes` pair.
- `git log --oneline` shows one English commit per requested point in the required order; `git status --short` shows only the three pre-existing untracked runtime/backup files.
- Produce the final report: done, skipped, questions; explicitly state that the AudioPopup warning was investigated and left as decided.
