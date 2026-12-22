# Dock Icons and Reorder Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show real app icons in the Control Center dock list and allow horizontal drag reordering of dock icons with persisted order.

**Architecture:** `CCDockPage.qml` reuses the existing `entry.icon` → `Quickshell.iconPath` → `IconImage` pattern. `DockConfig.movePinnedApp(from, to)` reorders the canonical `pinnedApps` array and saves. `Dock.qml` uses a `MouseArea` drag with drop-index math and guards the auto-hide timer during drag.

**Tech Stack:** Quickshell QML, Qt Quick, `IconImage`, `MouseArea` drag, scratch Node/Python assertions, isolated `qs` smoke.

**Spec:** `docs/superpowers/specs/2026-11-25-dock-icons-reorder-design.md`

## Global Constraints
- Do not modify `AppLauncher.qml`, `usage.default.json`, `usage.json`, `bar-config.json`, `ui-style.json`, `dock-config.default.json`, any backup file, niri config, or `qmldir`.
- Keep dock config schema v1, the `enabled` compatibility field, and the all-apps list behavior from the previous change.
- Local delivery only via `git merge --ff-only` into `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell`; no push.
- Verification baseline: `qmllint` exit 0, 0 errors, ≤957 warnings.

## Review Focus
- An app icon with an absolute path or an empty `icon` — expected: absolute path passed through, empty falls back to the Nerd glyph; pinned by Task 1's structural icon checks.
- A drag during the 300 ms hide window — expected: panel stays revealed and no hide is scheduled mid-drag; pinned by Task 2's structural `dragging` guards.
- A click without movement — expected: app still launches and order is unchanged; pinned by Task 2's `drag.threshold` and `dragged` flag assertions.
- Stale pins that match no installed app — expected: remain in `pinnedApps` in place while visible pins are reordered; pinned by Task 2's behavior case.
- Live runtime state — expected: `ui-style.json`, `dock-config.json`, and backups byte-identical after delivery; pinned by Task 3's delivery assertion.

---

### Task 1: App icons in the Control Center dock list

**Files:** Modify `controlcenter/CCDockPage.qml`

**Interfaces:** Consumes `appRows[*].icon`, `id`, `name` from `DockConfig.availableApps`. Produces icon-bearing rows; `DockConfig.togglePin` click behavior unchanged.

- [ ] **Step 1: Write the failing test** — create `/tmp/opencode/dock-icons-assert.py` asserting `CCDockPage.qml` imports `Quickshell` and `Quickshell.Widgets`, declares `iconSource` from `modelData.icon` via `Quickshell.iconPath`, renders `IconImage` bound to that source with a glyph fallback, and keeps `required property int index`.
- [ ] **Step 2: Run it** — expected nonzero, icon assertions false.
- [ ] **Step 3: Implement** — add the icon resolution block and `IconImage` to each app row; keep the pin-state glyph as a small right-side indicator and keep name elision.
- [ ] **Step 4: Run test, full-tree `qmllint`, smoke** — expected all true, 0 errors/≤957 warnings, 2/2 alive.
- [ ] **Step 5: Commit** — `git commit -m "feat(controlcenter): show app icons in dock settings"`.

### Task 2: Drag reorder in the dock

**Files:** Modify `DockConfig.qml`, `Dock.qml`

**Interfaces:** Consumes `DockConfig.resolvedPins`, `pinnedApps`, `iconSize`, `save()`. Produces `DockConfig.movePinnedApp(from, to)` and drag UI that calls it.

- [ ] **Step 1: Write failing tests** — `/tmp/opencode/dock-reorder-assert.py` (structural) and `/tmp/opencode/dock-reorder-logic.js` (behavior). Behavior cases: forward move of 3 pins, backward move, stale pin preserved, out-of-range no-op, new array assigned, `save()` called exactly on successful moves.
- [ ] **Step 2: Run them** — expected nonzero; function missing.
- [ ] **Step 3: Implement** — add `movePinnedApp` to `DockConfig.qml`; add delegate index, drag properties, `dragging` guards, and drop-index math to `Dock.qml`.
- [ ] **Step 4: Run tests, `qmllint`, smoke** — expected all true; lint/smoke green.
- [ ] **Step 5: Commit** — `git commit -m "feat(dock): drag to reorder pinned apps"`.

### Task 3: Keyboard focus fixes from the prior full-list review

**Files:** Modify `controlcenter/CCDockPage.qml`, `ControlCenter.qml`

**Interfaces:** Consumes `cc.contentFocusIndex`, `cc.navZone`, `cc.currentPage`, `DockConfig.availableApps`; produces focus-follow scrolling and focus retention after pin toggles.

- [ ] **Step 1: Write failing tests** — `/tmp/opencode/dock-keyboard-assert.py` asserting `Connections` on `dockPage.cc` with `onContentFocusIndexChanged`, a `ensureFocusVisible()` function using `itemAtIndex` and `contentY`, and post-toggle focus recomputation in `activateFocused`.
- [ ] **Step 2: Run them** — expected nonzero.
- [ ] **Step 3: Implement** — scroll the focused row into view and restore focus to the toggled app's new index.
- [ ] **Step 4: Run tests, `qmllint`, smoke** — expected all true; lint/smoke green.
- [ ] **Step 5: Commit** — `git commit -m "fix(controlcenter): keep dock focus visible and stable"`.

### Task 4: Local delivery and final verification

- [ ] **Step 1** Record hashes of `ui-style.json`, `dock-config.json`, backups, and `dock-config.default.json` in the live checkout.
- [ ] **Step 2** Fast-forward `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell` from the previous head; no push.
- [ ] **Step 3** Verify byte parity of all changed QML files, unchanged runtime hashes, clean live status except pre-existing untracked runtime files.
- [ ] **Step 4** Fresh whole-branch review; fix Critical/Important by RED→GREEN, defer minors; record evidence in the ledger.
