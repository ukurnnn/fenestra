# Bar frames and bottom dock Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Restore island outlines for the calendar/player bar modules and add an off-by-default bottom dock with pinned app icons, running markers, and a dedicated control-center settings page.

**Architecture:** `DockConfig.qml` is a `pragma Singleton` owning version-1 JSON config and the pinned-first app list; `Dock.qml` is an isolated bottom `PanelWindow` using `GlassSurface` and its own window-polling process; `CCDockPage.qml` is a loaded control-center page. The launcher, its frecency, popups, and bar geometry stay untouched.

**Tech Stack:** Qt Quick / Quickshell QML, `FileView` + `Process` config IO, `DesktopEntries`, `IconImage`, Niri JSON IPC.

**Spec:** `docs/superpowers/specs/2026-11-25-bar-frames-and-dock-design.md`

## Global Constraints

- No changes to launcher ranking, frecency, `usage.json`, IPC targets, bar module order, bar geometry, or calendar/player popups.
- `dock-config.json` is new and user-owned; never overwrite it on load failure, and never touch `ui-style.json` or existing `.bak-*` files.
- `configVersion: 1`; defaults `enabled: false`, `iconSize: 36`, `pinnedApps: []`; `iconSize` clamps to 24–56.
- Dock height is `iconSize + 16`; hidden dock reserves no `exclusiveZone`.
- No push. Delivery is a local fast-forward into `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell` only.
- Full-tree `qmllint` baseline: exit 0, 0 errors, 956 warnings.

## Review Focus

- A corrupt or absent `dock-config.json` must leave defaults in memory and must not overwrite the file — pinned by Task 2 assertions and the Task 3 smoke.
- `enabled: true` with no resolvable pins must show no strip and reserve no `exclusiveZone` — pinned by Task 3 assertions.
- A pinned app must always be reachable in the settings list and unpinnable — pinned by Task 2 `availableApps` assertions and Task 4 page assertions.
- Launcher ranking/frecency and popups must not change — pinned by Task 1/3/4 file-scope assertions.
- Worktree edits must reach the shell that actually runs — pinned by Task 5 byte comparison and `git rev-parse` on both paths.

---

### Task 1: Island outlines for player and calendar

**Files:**
- Modify: `shell.qml:234` (`mprisIsland.borderWidth`), `shell.qml:278` (`centerIsland.borderWidth`)

**Interfaces:**
- Consumes: `BarConfig.style` (`"islands" | "monolithic" | "full"`).
- Produces: no new API.

- [ ] **Step 1: Write the failing test**

Create `/tmp/opencode/dock-assert.py` with a `frames_islands_border` check: read `shell.qml`, locate the blocks beginning `id: mprisIsland` and `id: centerIsland`, and assert each contains the exact line `borderWidth: BarConfig.style === "islands" ? 1 : 0`. Also assert that `CalendarPopup.qml` and `PlayerPopup.qml` contain no `borderWidth` line added by this change. Print `frames_islands_border=<bool>` and exit nonzero on failure.

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 /tmp/opencode/dock-assert.py`
Expected: `frames_islands_border=False`, exit 1.

- [ ] **Step 3: Change the two island borders**

Replace `borderWidth: 0` in both located blocks with `borderWidth: BarConfig.style === "islands" ? 1 : 0`. Change nothing else in `shell.qml`.

- [ ] **Step 4: Run test to verify it passes**

Run: `python3 /tmp/opencode/dock-assert.py`
Expected: `frames_islands_border=True`, exit 0.

- [ ] **Step 5: Commit**

```bash
git add shell.qml
git commit -m "fix(bar): outline player and clock islands in islands style"
```

### Task 2: DockConfig singleton and default config

**Files:**
- Create: `DockConfig.qml`, `dock-config.default.json`

**Interfaces:**
- Consumes: `DesktopEntries.applications.values`, `Quickshell.env`, `FileView`, `Process` (same pattern as `BarConfig.qml:231-281`).
- Produces: `DockConfig.enabled` (bool), `DockConfig.iconSize` (int), `DockConfig.pinnedApps` (string array), `DockConfig.availableApps` (array of entries, pinned first, then non-hidden entries sorted by name), `DockConfig.refreshApps()`, `DockConfig.setEnabled(bool)`, `DockConfig.setIconSize(real)`, `DockConfig.togglePin(string)`, `DockConfig.save()`.

- [ ] **Step 1: Write the failing test**

Append to `/tmp/opencode/dock-assert.py` a `config_contract` check asserting:
- `dock-config.default.json` parses to exactly `{"configVersion":1,"enabled":false,"iconSize":36,"pinnedApps":[]}`.
- `DockConfig.qml` starts with `pragma Singleton`, declares `configVersion: 1`, paths `configDir + "/dock-config.json"` and `repoDir + "/dock-config.default.json"`, and defines all seven produced symbols above.
- `setIconSize` contains `Math.max(24, Math.min(56`.
- The `FileView` for the runtime file has `onLoadFailed` that does **not** call `save()`.
- `availableApps` ordering logic contains pinned-first handling and `localeCompare`.
Print `config_contract=<bool>` and include it in the exit status.

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 /tmp/opencode/dock-assert.py`
Expected: `config_contract=False` (the two new files do not exist).

- [ ] **Step 3: Implement `DockConfig.qml` and `dock-config.default.json`**

Follow `BarConfig.qml`: `FileView` with `watchChanges: true`, `printErrors: false`, `preload: true`; on load, `JSON.parse` and accept only `configVersion === 1`, booleans for `enabled`, clamped integers for `iconSize`, string arrays for `pinnedApps`; on any failure keep defaults. `save()` writes exactly the four schema keys through a `Process` with the same shell-quoting pattern as `BarConfig.qml:264-281`. `refreshApps()` rebuilds `availableApps` from pins (resolved against installed, non-hidden entries, in pin order) followed by remaining non-hidden entries sorted by `name.localeCompare`. Add `Connections { target: DesktopEntries; function onApplicationsChanged() { refreshApps() } }`.

- [ ] **Step 4: Run test to verify it passes**

Run: `python3 /tmp/opencode/dock-assert.py`
Expected: `config_contract=True`, exit 0.

- [ ] **Step 5: Commit**

```bash
git add DockConfig.qml dock-config.default.json
git commit -m "feat(dock): add versioned dock config singleton"
```

### Task 3: Bottom dock window

**Files:**
- Create: `Dock.qml`
- Modify: `shell.qml` (instantiate `Dock { id: dock }` next to `AppLauncher`)

**Interfaces:**
- Consumes: `DockConfig.enabled`, `.iconSize`, `.pinnedApps`, `.availableApps`; `GlassSurface`; `DesktopEntries`; `Quickshell.iconPath`; `niri msg --json windows`.
- Produces: no new API; runtime-only component.

- [ ] **Step 1: Write the failing test**

Append to `/tmp/opencode/dock-assert.py` a `dock_runtime` check asserting:
- `Dock.qml` is a `PanelWindow` with `anchors.bottom: true`, no `top/left/right` anchors, and `exclusiveZone` bound to its height only when visible.
- `visible` requires `DockConfig.enabled`, at least one resolved pinned app, and `!` empty pins.
- Height expression is `DockConfig.iconSize + 16`.
- It contains a `BackgroundEffect.blurRegion` gated by `Theme.glassEnabled && Theme.glassBlur && <surface>.visible`.
- It uses `GlassSurface`, `IconImage`, `Quickshell.iconPath(..., "application-x-executable")`, and `entry.execute()`.
- It contains `niri`, `msg`, `--json`, `windows`, and a `Timer` with `interval: 10000`.
- `AppLauncher.qml`, `usage.default.json`, and every `controlcenter/*Page.qml` are byte-identical to their `3f607fd` versions.
Print `dock_runtime=<bool>` and include it in the exit status.

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 /tmp/opencode/dock-assert.py`
Expected: `dock_runtime=False`.

- [ ] **Step 3: Implement `Dock.qml` and wire it into `shell.qml`**

Use a `Row` of pinned entries inside a `GlassSurface`; each icon is an `IconImage` with a fallback glyph, and a small dot appears under icons whose normalized `app_id` is in the locally collected `runningIds`. Do not call any focus/activation command. Add `Dock { id: dock }` after `AppLauncher` in `shell.qml` without touching bar code.

- [ ] **Step 4: Run test to verify it passes**

Run: `python3 /tmp/opencode/dock-assert.py`
Expected: `dock_runtime=True`, exit 0.

- [ ] **Step 5: Lint and smoke**

Create `/tmp/opencode/dock-smoke.sh` following the existing isolated pattern in `/tmp/opencode/task6b-smoke.sh`: for each case, copy the **worktree** into a fresh temp dir, set `XDG_CONFIG_HOME`/`XDG_CACHE_HOME` inside that temp dir, copy the live config's `*.json` files there, start `qs -p <tmp>` in the background, sleep 12, check the PID is alive, kill it by PID, and compare `ui-style.json` before/after. Run:

```bash
find . -path ./.git -prune -o -name '*.qml' -print0 | xargs -0 qmllint > /tmp/opencode/dock-lint.txt 2>&1
echo "LINT=$? ERRORS=$(grep -c 'Error:' /tmp/opencode/dock-lint.txt) WARNINGS=$(grep -c 'Warning:' /tmp/opencode/dock-lint.txt)"
bash /tmp/opencode/dock-smoke.sh
```

Expected: `LINT=0 ERRORS=0`; warnings may rise above the 956 baseline only if new files introduce them, and each new warning must be inspected. Smoke reports `ALIVE_BEFORE=yes`, `CFG_PRESERVED=yes`, no new QML errors, and no `dock-config.json` created (defaults only, no setting changed).

- [ ] **Step 6: Commit**

```bash
git add Dock.qml shell.qml
git commit -m "feat(dock): add hidden-by-default bottom app dock"
```

### Task 4: Control center dock page

**Files:**
- Create: `controlcenter/CCDockPage.qml`
- Modify: `controlcenter/qmldir`, `ControlCenter.qml:144-153,182-193,211-307,1357-1419`

**Interfaces:**
- Consumes: `DockConfig` API from Task 2; `cc` page property pattern from `CCBarPage.qml`.
- Produces: page id `"dock"` in `ControlCenter.pages`.

- [ ] **Step 1: Write the failing test**

Append to `/tmp/opencode/dock-assert.py` a `dock_page` check asserting:
- `pages` contains `{ id: "dock", icon: "󰅒", label: "Док" }` immediately after the `"bar"` entry, and existing page ids remain in their current order.
- `contentCount` has `if (pageId === "dock") return 2 + Math.min(8, DockConfig.availableApps.length)`.
- `activateFocused` has a `currentPage === "dock"` branch: index 0 calls `DockConfig.setEnabled(!DockConfig.enabled)`, index 1 cycles `[28, 36, 44]`, index ≥ 2 calls `DockConfig.togglePin(...)` for the corresponding item among the first eight available apps.
- A `Loader` with `source: "controlcenter/CCDockPage.qml"`, `visible: root.currentPage === "dock"`, and the standard `onLoaded` cc binding exists.
- `CCDockPage.qml` renders an enable control, an icon-size control, up to eight app rows with pin state, and a hint row when `DockConfig.enabled && DockConfig.pinnedApps.length === 0`.
- `qmldir` contains `CCDockPage 1.0 CCDockPage.qml`.
Print `dock_page=<bool>` and include it in the exit status.

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 /tmp/opencode/dock-assert.py`
Expected: `dock_page=False`.

- [ ] **Step 3: Implement the page and navigation wiring**

Model the page on `CCBarPage.qml`: a `Flickable` with `property var cc`, the same opacity/visibility/transform pattern, and rows bound to `DockConfig`. Keep the generic keyboard handler for this page (no special Up/Down remapping): index 0 = enable, index 1 = size, indices 2–9 = app pins. All mouse clicks call the same `DockConfig` setters as `activateFocused`.

- [ ] **Step 4: Run test to verify it passes**

Run: `python3 /tmp/opencode/dock-assert.py`
Expected: `dock_page=True`, exit 0.

- [ ] **Step 5: Lint and smoke**

Add a second case to `/tmp/opencode/dock-smoke.sh` that, while `qs` is alive, runs `qs -p <tmp> ipc call controlcenter toggle` and records `IPC_EXIT`. Then run the Task 3 Step 5 lint/smoke commands again.

Expected: lint still has 0 errors with no new warnings; both smoke cases report `ALIVE_AFTER=yes`, `IPC_EXIT=0`, `CFG_PRESERVED=yes`; no new QML errors in either log.

- [ ] **Step 6: Commit**

```bash
git add ControlCenter.qml controlcenter/qmldir controlcenter/CCDockPage.qml
git commit -m "feat(controlcenter): add dock settings page"
```

### Task 5: Local delivery to the live shell

**Files:** none (deployment only)

**Interfaces:**
- Consumes: commits from Tasks 1–4 on `feature/obsidian-glass-refine`.
- Produces: live `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell` at the same HEAD, no push.

- [ ] **Step 1: Record the runtime state**

Run:

```bash
sha256sum "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/ui-style.json"
git -C "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" rev-parse --short HEAD
```

Expected: a recorded hash and `0cb75f8`.

- [ ] **Step 2: Fast-forward the live checkout**

Run: `git -C "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" merge --ff-only feature/obsidian-glass-refine`
Expected: fast-forward to the Task 4 commit; no push.

- [ ] **Step 3: Verify parity and runtime safety**

Run:

```bash
cmp -s shell.qml "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/shell.qml" && echo SHELL_MATCH=yes
cmp -s Dock.qml "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/Dock.qml" && echo DOCK_MATCH=yes
cmp -s DockConfig.qml "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/DockConfig.qml" && echo CONFIG_MATCH=yes
sha256sum "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/ui-style.json"
git -C "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" status --short
```

Expected: all three `*_MATCH=yes`, unchanged `ui-style.json` hash, live status shows only the two known `ui-style.json.bak-*` files. The running shell still needs a manual restart to load the new code; the user decides when.
