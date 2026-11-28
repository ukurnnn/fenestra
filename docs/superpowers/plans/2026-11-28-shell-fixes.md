# Shell Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix MPRIS status, tile layouts, dock hover region and settings, and add a light CPU/RAM popup, with one commit per numbered item.

**Architecture:** Small JS helpers hold pure selection/normalization/history rules and are called from QML; the existing QML patterns (singleton config, `GlassSurface`, `PopupWindow`, `Region` mask) are reused. Each item gets a failing test first, then a minimal change and a live shell check.

**Tech Stack:** Quickshell 0.3.2 / Qt Quick QML, Node for JS helper tests, Python for structural QML assertions, `qmllint`, `qs`, `grim`.

**Spec:** `docs/superpowers/specs/2026-11-28-shell-fixes-design.md`

## Global Constraints

- One commit per numbered item; docs committed separately.
- Never edit the control-center sidebar (`ControlCenter.qml:1187-1245`), bar layout/order, or untracked runtime files.
- If a page edit regresses, `git checkout -- <page>` and redo; no stacked patches.
- Every touched QML file must pass `qmllint`; shell must start with no errors in `qs log`.
- Verification order: RED test → minimal code → GREEN test → `qmllint` → restart `qs` → screenshot/log check → commit.

## Review Focus

- Two MPRIS sources, one pinned but paused: bar must show the pinned source and its real paused state, not silently follow the other playing source. Test: `player-selection.test.js` pinned-vs-playing case.
- Pinned source disappears and two others play: pin clears, one deterministic source wins. Test: `player-selection.test.js` missing-pin case.
- Wide control-center page with 1, 3 or 6 tiles: equal widths, constant gap, no oversized holes, no last-row stretch. Test: `tiles-assert.py` over `controlcenter/*.qml`.
- Pointer over the bottom of a window outside the dock: no reveal and no click capture. Test: `dock-assert.py` plus live screenshot/log check.
- Old dock config without `position` and malformed `position`: defaults to `bottom`, config still loads. Test: `dock-config.test.js` + config fallback check.
- Sysmon history beyond 60 samples and a hidden popup: array stays capped, no extra Process/Timer. Test: `monitor-history.test.js` + structural check.

---

### Task 1: One active MPRIS source

**Files:**
- Create: `player-selection.js`, `/tmp/opencode/player-selection.test.js`
- Modify: `MprisModule.qml`, `PlayerPopup.qml`, `ControlCenter.qml`, `shell.qml`

**Interfaces:**
- Consumes: `Mpris.players.values`, `PlayerPopup.pinnedId/selectPlayer(identity)/player`.
- Produces: `PlayerSelection.choose(players, pinnedId, isFresh)` → `{ player, pinnedId }`; `MprisModule.popup`; a bar source chip that cycles identities.

- [ ] **Step 1: Reproduce with two D-Bus MPRIS sources** and capture current bar/popup state via `qs log`/screenshot. Write `player-selection.test.js` asserting: pinned source wins over a playing unpinned source; missing pin is cleared; among playing fresh sources the pinned or first listed source is stable; no fresh source returns `player: null`.
- [ ] **Step 2: Run `node /tmp/opencode/player-selection.test.js`; expect FAIL** because `player-selection.js` does not exist.
- [ ] **Step 3: Implement `player-selection.js` with `choose(players, pinnedId, isFresh)`**, then call it from `MprisModule.updatePlayer`, `PlayerPopup.updatePlayer` and `ControlCenter.updatePlayer`; wire `MprisModule.popup: playerPopup` in `shell.qml` and add the source chip with a cycling click handler. Keep existing stale/grace timers intact.
- [ ] **Step 4: Run the test (PASS), `qmllint` the four QML files**, restart `qs`, verify with two sources that chip/identity and play state agree with the popup, then commit as `fix(player): keep one active MPRIS source in bar`.

### Task 2: Even tiles on every control-center page

**Files:**
- Modify: `controlcenter/CCGeneralPage.qml`, `controlcenter/CCNetworkPage.qml`, `controlcenter/CCAudioPage.qml`, `controlcenter/CCDisplayPage.qml`, `controlcenter/CCPowerPage.qml`, `controlcenter/CCBarPage.qml`, `controlcenter/CCDockPage.qml`, `controlcenter/CCColorsPage.qml`, `controlcenter/CCNotificationsPage.qml`, `controlcenter/CCBluetoothPage.qml`, `ControlCenter.qml` (quickTiles only), `/tmp/opencode/tiles-assert.py`

**Interfaces:**
- Consumes: per-page minimum tile width, one gap constant, parent width.
- Produces: uniform formula `cols = clamp(1, count, floor((width+gap)/(minTileW+gap)))`, `tileW = (width-(cols-1)*gap)/cols`, `columnSpacing/rowSpacing = gap`, fixed `tileH`; wrapper height `rows*tileH + (rows-1)*gap`.

- [ ] **Step 1: Write `tiles-assert.py`** that walks the listed files and fails on `columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0`, on tile `width` not bound to the computed `tileW`, or on a grid without a fixed height. Assert the sidebar delegate block is byte-identical to HEAD.
- [ ] **Step 2: Run it; expect FAIL** on the current distributed-spacing grids.
- [ ] **Step 3: Edit one page at a time in this order**: General → quickTiles header → Network → Audio → Display → Power → Bar → Dock → Colors → Notifications → Bluetooth. After each page, run `qmllint <file>` and inspect `git diff` for that page only; revert the page if the diff touches unrelated blocks.
- [ ] **Step 4: Run `tiles-assert.py` (PASS), full-tree `qmllint`, restart `qs`** and check control-center pages via screenshot/pixel geometry; commit as `style(controlcenter): fill tile groups evenly`.

### Task 3: Restrict dock hover zone

**Files:**
- Modify: `Dock.qml`, `/tmp/opencode/dock-assert.py`

**Interfaces:**
- Consumes: `stripHeight`, `dockSurface`, `dockRow`, `DockConfig.resolvedPins`.
- Produces: `stripMouse` (narrow edge strip), `dockMouse` (dock surface area), `syncHover()` deferred with `Qt.callLater`.

- [ ] **Step 1: Write `dock-assert.py`** asserting no MouseArea with `anchors.fill: parent`, presence of the strip and dock MouseAreas, shared `syncHover`, and helper `hovered` checking both areas.
- [ ] **Step 2: Run it; expect FAIL** on `hoverZone`.
- [ ] **Step 3: Replace `hoverZone` with two MouseAreas** and shared reveal/hide guarding; keep the existing `Region` mask and running-app markers unchanged.
- [ ] **Step 4: Run the test (PASS), `qmllint Dock.qml`, restart `qs`**, verify reveal only at the edge/dock and no errors in `qs log`; commit as `fix(dock): limit hover reveal to edge strip and dock`.

### Task 4: Dock size slider and position setting

**Files:**
- Create: `dock-config.js`, `/tmp/opencode/dock-config.test.js`
- Modify: `DockConfig.qml`, `Dock.qml`, `controlcenter/CCDockPage.qml`, `dock-config.default.json`, `README.md`

**Interfaces:**
- Consumes: `DockConfig.iconSize`, `setIconSize(v)`, XDG `dock-config.json`.
- Produces: `DockConfig.position` ∈ `bottom|left|right|top`, `setPosition(v)`, `Dock.normalizedEdge` and `vertical` properties; slider writes through `setIconSize`.

- [ ] **Step 1: Write `dock-config.test.js`** asserting `normalizePosition` maps missing/unknown/case variants to `bottom` and preserves the four valid values; `clampIconSize` keeps 24–56.
- [ ] **Step 2: Run it; expect FAIL** because `dock-config.js` is absent.
- [ ] **Step 3: Add helpers and wire config**: `DockConfig` imports them, reads/writes `position` with schema version 1, default JSON includes `position: "bottom"`; `Dock.qml` lays out strip/surface for all four edges (top below the bar), vertical mode uses `GridLayout` flow and Y-axis drag; `CCDockPage.qml` replaces the three size tiles with a `Slider` and adds four position tiles using the same tile formula as Task 2.
- [ ] **Step 4: Run tests (PASS), `qmllint` touched files, restart `qs`**, verify config round-trip and each edge visually via screenshots; commit as `feat(dock): add size slider and edge position settings`.

### Task 5: Minimal CPU/RAM popup

**Files:**
- Create: `monitor-history.js`, `SystemMonitorPopup.qml`, `/tmp/opencode/monitor-history.test.js`
- Modify: `SystemMonitorModule.qml`, `shell.qml`

**Interfaces:**
- Consumes: `SystemMonitorModule.cpuUsage/ramUsage`, one 1-second `Process`.
- Produces: `MonitorHistory.push(history, value, max)` → new capped array; module properties `cpuHistory/ramHistory` and `popup`; popup `anchorItem`.

- [ ] **Step 1: Write `monitor-history.test.js`** asserting the 60-sample cap, oldest-sample eviction and that the input array is not mutated.
- [ ] **Step 2: Run it; expect FAIL** because `monitor-history.js` is absent.
- [ ] **Step 3: Implement the helper and QML popup**: one `PopupWindow` anchored under `sysRow`, `GlassSurface` card with two labels/values and two small `Canvas` sparklines, `CloseHandler`; module clicks toggle popup and append samples in the existing `onStreamFinished` (no new timer/process).
- [ ] **Step 4: Run tests (PASS), `qmllint` touched files, restart `qs`**, verify popup opens/closes, graphs change once per second and `qs log` stays clean; commit as `feat(sysmon): add minimal CPU/RAM history popup`.
