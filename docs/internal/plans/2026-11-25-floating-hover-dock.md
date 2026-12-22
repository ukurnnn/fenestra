# Floating Hover Dock Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make only the dock window floating and always enabled, revealed by an invisible 12 px bottom hover zone, with no reserved screen space.

**Architecture:** `Dock.qml` becomes a single transparent full-width bottom `PanelWindow` with `exclusiveZone: 0` and a `Region` mask: a permanent 12 px hover strip plus a `GlassSurface` that floats 12 px above the edge and animates in/out. `DockConfig.enabled` stays in the version-1 JSON schema for compatibility but no longer gates the dock. The control-center dock page loses its enable row, so its keyboard indices shift down by one.

**Tech Stack:** Quickshell QML, Qt Quick, `Quickshell.Wayland`, `Region` masks, `MouseArea`, `Timer`, `NumberAnimation`.

**Spec:** `docs/superpowers/specs/2026-11-25-floating-hover-dock-design.md`

## Global Constraints

- Local delivery only via `git merge --ff-only` into `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell`; **no push**.
- Do not modify `ui-style.json`, `bar-config.json`, `dock-config.json`, or pre-existing `*.bak-*` files in the live config. `dock-config.default.json` and `DockConfig.qml` stay on schema version 1.
- Do not modify `shell.qml`, `BarConfig.qml`, `AppLauncher.qml`, `usage.default.json`, `niri` config, any `controlcenter/*Page.qml` other than `CCDockPage.qml`, or bar geometry/module order.
- Keep `qmldir` registrations intact: `Dock`, `DockConfig`, `CCDockPage`.
- Verification baseline: full-tree `qmllint` exit 0, 0 errors, 957 warnings; new warnings require explanation in the local ledger.
- Structural assertions live in `/tmp/opencode/hover-dock-assert.py` (scratch, not committed); isolated smoke runs use copied config directories with separate `XDG_CONFIG_HOME`/`XDG_CACHE_HOME`.

## Review Focus

- Pointer leaves the strip before reaching the raised surface — expected: dock hides after ~300 ms, not instantly and not never; pinned by Task 1's `hideTimer` interval/onTriggered assertions.
- Pointer enters the raised surface while the hide timer is running — expected: timer cancelled, dock stays visible; pinned by Task 1's `onEntered: root.cancelHide()` assertion.
- No pinned application resolves — expected: no hover window intercepts input and no strip is present; pinned by Task 1's `visible` assertion on `DockConfig.resolvedPins.length`.
- Dock appears/disappears — expected: ordinary windows never shift; pinned by Task 1's `exclusiveZone: 0` assertion.
- Removing the enable row must not desynchronise mouse rows, keyboard rows, and `contentCount` — expected: index 0 = icon size, indices 1–8 = pins; pinned by Task 2's `dock_settings_contract` assertion.
- The running-app poller must not silently stop when the dock is temporarily hidden — expected: it runs for all resolved pins regardless of hover state; pinned by Task 1's poller-running assertion.

---

### Task 1: Floating dock window with hover reveal

**Files:**
- Modify: `Dock.qml`

**Interfaces:**
- Consumes: `DockConfig.resolvedPins`, `DockConfig.iconSize`; `GlassSurface`, `DesktopEntries`-derived entries, `Quickshell.iconPath`, `entry.execute()`, `niri msg --json windows` (all already in `Dock.qml`).
- Produces: `dockRoot.revealed` (bool), `dockRoot.cancelHide()`, `dockRoot.scheduleHide()`; `DockConfig.enabled` no longer consumed by `Dock.qml`.

- [ ] **Step 1: Write the failing test**

Create `/tmp/opencode/hover-dock-assert.py` with a `dock_floating_hover` check that reads `Dock.qml` and asserts:
- root is `PanelWindow`, anchors contain `bottom: true`, `left: true`, `right: true`, and no `anchors.top`;
- `exclusiveZone: 0` and `WlrLayershell.keyboardFocus: WlrKeyboardFocus.None`;
- `mask: Region` present and a `hoverStrip` item with `anchors.bottom: parent.bottom`, height 12, `MouseArea` with `hoverEnabled: true`, `onEntered` setting `root.revealed = true` and calling `root.cancelHide()`, `onExited` calling `root.scheduleHide()`;
- `Timer` with `interval: 300`, `repeat: false`, `onTriggered: root.revealed = false`;
- `dockSurface.anchors.bottomMargin` expression uses `root.revealed` and a 12 px float gap, with `Behavior on anchors.bottomMargin`, `Behavior on opacity`, and `Behavior on scale`;
- `visible` contains `DockConfig.resolvedPins.length > 0` and does **not** contain `DockConfig.enabled`;
- the `niri` poller `Timer` has `running: root.visible` and `interval: 10000`;
- blur region gate uses `Theme.glassEnabled && Theme.glassBlur && root.revealed && dockSurface.visible`.

Print `dock_floating_hover=<bool>` and exit nonzero on failure.

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 /tmp/opencode/hover-dock-assert.py`
Expected: `dock_floating_hover=False`, exit 1.

- [ ] **Step 3: Rewrite `Dock.qml`**

Keep the existing icon delegate, `runningIds` state, `windowsProc`, and the 10 s poller. Change the window to a full-width transparent bottom `PanelWindow` with `implicitHeight: 12 + 12 + DockConfig.iconSize + 16`, `exclusiveZone: 0`, `WlrLayershell.keyboardFocus: WlrKeyboardFocus.None`, and a `Region` mask that is the hover strip when hidden and the full window area when revealed. Add `hoverStrip` (12 px, full width) with the hover handlers from Step 1, `hideTimer`, `cancelHide()`, `scheduleHide()`, and `revealed` property. Anchor `dockSurface` to the bottom with `anchors.bottomMargin: root.revealed ? 12 : -dockSurface.height - 4`, `opacity: root.revealed ? 1 : 0`, `scale: root.revealed ? 1 : 0.96`, and the three behaviors from Step 1. Give the surface its own `MouseArea` whose `onEntered` calls `root.cancelHide()` and `onExited` calls `root.scheduleHide()`; place it above the icon delegates without swallowing their clicks (`z` on the surface area, `MouseArea` with `hoverEnabled: true` and no `onClicked`). Gate `visible` only on resolved pins. Gate blur on `root.revealed`.

- [ ] **Step 4: Run tests and lint**

Run: `python3 /tmp/opencode/hover-dock-assert.py && find . -path ./.git -prune -o -name '*.qml' -print0 | xargs -0 qmllint > /tmp/opencode/hover-dock-lint.txt 2>&1; echo EXIT=$?`
Expected: assertion `dock_floating_hover=True`; `qmllint` exit 0, 0 errors, ≤957 warnings. Record any new warning in the local ledger with a reason.

- [ ] **Step 5: Isolated smoke**

Create `/tmp/opencode/hover-dock-smoke.sh` from `/tmp/opencode/dock-smoke.sh`: copy the worktree to a temporary dir, set isolated `XDG_CONFIG_HOME`/`XDG_CACHE_HOME`, start `qs -p`, wait 12 s, assert process alive, `ui-style.json` byte-identical, no stderr. Run two cases: default live JSONs, and controlcenter IPC toggle (`qs -p ... ipc call controlcenter toggle`, exit 0). Expected: both cases alive, `CFG_PRESERVED=yes`, `IPC_EXIT=0`, `ERR_LINES=0`.

- [ ] **Step 6: Commit**

```bash
git add Dock.qml
git commit -m "feat(dock): float the dock and reveal it on bottom hover"
```

### Task 2: Always-on dock settings without the enable row

**Files:**
- Modify: `ControlCenter.qml` (`contentCount` dock branch, `activateFocused` dock branch)
- Modify: `controlcenter/CCDockPage.qml`

**Interfaces:**
- Consumes: `DockConfig.iconSize`, `DockConfig.setIconSize(real)`, `DockConfig.availableApps`, `DockConfig.pinnedApps`, `DockConfig.resolvedPins`, `DockConfig.togglePin(string)`, `DockConfig.isPinned(string)`.
- Produces: dock page keyboard mapping `0 = size`, `1..8 = pins`; no `setEnabled` call anywhere in the page or `ControlCenter.qml`.

- [ ] **Step 1: Write the failing test**

Append to `/tmp/opencode/hover-dock-assert.py` a `dock_settings_contract` check asserting:
- `ControlCenter.qml` contains `if (pageId === "dock") return 1 + Math.min(8, DockConfig.availableApps.length)`;
- its dock branch contains `[28, 36, 44]` and uses `idx - 1` for the app index, and contains no `DockConfig.setEnabled`;
- `CCDockPage.qml` contains no `DockConfig.setEnabled`, no `"Док включён"` and no `"Док выключен"`;
- size tiles use `contentFocusIndex === 0` and app rows use `contentFocusIndex === 1 + appRow.index`;
- the hint is `visible: DockConfig.resolvedPins.length === 0` and its text contains `"Закрепите хотя бы одно приложение"`;
- `DockConfig.qml` still defines `function setEnabled(` (kept for API compatibility) and `dock-config.default.json` is unchanged from base `7f4daba`.

Print `dock_settings_contract=<bool>`; exit nonzero on failure.

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 /tmp/opencode/hover-dock-assert.py`
Expected: `dock_floating_hover=True`, `dock_settings_contract=False`, exit 1.

- [ ] **Step 3: Update Control Center navigation**

Replace the dock `contentCount` value with `1 + Math.min(8, DockConfig.availableApps.length)`. In the `currentPage === "dock"` branch of `activateFocused`, make index 0 cycle `[28, 36, 44]` via `DockConfig.setIconSize(...)` and indices `>= 1` toggle `DockConfig.availableApps[idx - 1].id` via `DockConfig.togglePin(...)`, bounded by 8 and the list length. Remove the `DockConfig.setEnabled` call.

- [ ] **Step 4: Update `CCDockPage.qml`**

Remove the enable/disable rectangle and its two texts. Renumber keyboard focus: size tiles `0`, app rows `1 + index`. Keep the title, size selector, app rows, and hint; change the hint text to `"Закрепите хотя бы одно приложение"` and its visibility to `DockConfig.resolvedPins.length === 0`. Keep `DockConfig.qml` and `dock-config.default.json` byte-identical.

- [ ] **Step 5: Run tests, lint, and smoke**

Run: `python3 /tmp/opencode/hover-dock-assert.py && bash /tmp/opencode/hover-dock-smoke.sh` and repeat the full-tree `qmllint`.
Expected: both assertions `True`; both smoke cases alive with `IPC_EXIT=0`, `CFG_PRESERVED=yes`, `ERR_LINES=0`; `qmllint` exit 0, 0 errors, ≤957 warnings (one new Loader warning is acceptable only if identical to the existing pattern and recorded).

- [ ] **Step 6: Commit**

```bash
git add ControlCenter.qml controlcenter/CCDockPage.qml
git commit -m "feat(controlcenter): make dock always on and shift settings focus"
```

### Task 3: Local delivery and final verification

**Files:** none (deployment only).

**Interfaces:**
- Consumes: commits from Tasks 1–2 on `feature/obsidian-glass-refine`.
- Produces: live `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell` at the task-2 HEAD, no push.

- [ ] **Step 1: Record runtime state**

Run: `sha256sum "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/ui-style.json"` and `git -C "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" rev-parse --short HEAD`.
Expected: hash `aae2c3b0…` and the previous HEAD; also record `dock-config.json` content without modifying it.

- [ ] **Step 2: Fast-forward live checkout**

Run: `git -C "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" merge --ff-only feature/obsidian-glass-refine`
Expected: fast-forward to task-2 HEAD; no push.

- [ ] **Step 3: Verify parity and runtime safety**

Run `cmp -s` for `Dock.qml`, `DockConfig.qml`, `ControlCenter.qml`, `controlcenter/CCDockPage.qml`, `qmldir`, `controlcenter/qmldir`; re-run `sha256sum` on `ui-style.json` and `cat dock-config.json`.
Expected: all `MATCH=yes`; `ui-style.json` hash unchanged; `dock-config.json` unchanged; live `git status --short` shows only pre-existing untracked backups and `dock-config.json`.

- [ ] **Step 4: Commit-free finish**

Record verification evidence in `.superpowers/sdd/2026-11-25-floating-hover-dock/progress.md`, then run one whole-branch review before declaring completion. Visual confirmation after restarting Quickshell belongs to the user.
