# Dock App Filter Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Filter system/developer/helper entries out of the dock pin list while keeping already pinned apps visible.

**Architecture:** `DockConfig.qml` gains a local token list and `isHiddenApp(entry)`. `refreshApps()` keeps all non-`NoDisplay` entries for resolving pins, but builds the selectable list only from entries that pass the filter; resolved pins are placed first and the rest remain name-sorted.

**Tech Stack:** Quickshell QML, Qt Quick, `DesktopEntries`, JavaScript in QML, scratch Node/Python assertions, isolated `qs` smoke.

**Spec:** `docs/superpowers/specs/2026-11-25-dock-app-filter-design.md`

## Global Constraints

- Do not modify `AppLauncher.qml`, `usage.default.json`, `usage.json`, `bar-config.json`, `ui-style.json`, `dock-config.json`, `dock-config.default.json`, any backup file, niri config, or `CCDockPage.qml`.
- Keep `DockConfig` schema version 1 and the `enabled` compatibility field; keep `qmldir` registrations unchanged.
- Local delivery only via `git merge --ff-only` into `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell`; **no push**.
- Verification baseline: full-tree `qmllint` exit 0, 0 errors, ≤957 warnings.

## Review Focus

- A pinned app whose id/name matches a filter token — expected: still resolved and drawn in the dock, because filtering applies only to the selectable remainder; pinned by Task 1's `pinned_hidden_stays_resolved` case.
- A helper entry such as `Bulk Rename` or `CMake` — expected: absent from the selectable list even though `NoDisplay` is false; pinned by Task 1's `helper_hidden` case.
- A real app such as `Firefox` or `Files` — expected: present and name-sorted after resolved pins; pinned by Task 1's `real_app_kept` case.
- `DesktopEntries` still empty at startup — expected: no exception and empty `availableApps`; pinned by Task 1's `empty_entries` case.
- Runtime config state — expected: live `dock-config.json` and `ui-style.json` byte-identical after delivery; pinned by Task 2's delivery assertion.

---

### Task 1: Filter the selectable dock app list

**Files:**
- Modify: `DockConfig.qml`

**Interfaces:**
- Consumes: `DesktopEntries.applications.values`, `entry.id`, `entry.name`, `entry.noDisplay`, existing `root.pinnedApps`, `root.canonicalPin()`.
- Produces: `root.hiddenAppTokens` (array of lowercase substrings), `root.isHiddenApp(entry)` (bool), and unchanged `root.availableApps` / `root.resolvedPins` contracts.

- [ ] **Step 1: Write the failing tests**

Create `/tmp/opencode/dock-filter-assert.py` (structural) and `/tmp/opencode/dock-filter-logic.js` (behavior). The JS test extracts `canonicalPin`, `isHiddenApp`, `refreshApps`, `hiddenAppTokens`, and a stub `root` from `DockConfig.qml`, then asserts:
- `helper_hidden`: `{id:"thunar-bulk-rename.desktop", name:"Bulk Rename"}` and `{id:"cmake-gui.desktop", name:"CMake"}` return true from `isHiddenApp`.
- `launcher_hidden`: `{id:"jconsole-java21-openjdk.desktop", name:"OpenJDK Java 21 Console"}` returns true.
- `real_app_kept`: `{id:"firefox.desktop", name:"Firefox"}` and `{id:"org.gnome.Nautilus.desktop", name:"Files"}` return false.
- `pinned_hidden_stays_resolved`: with entries `[{id:"thunar.desktop",name:"Thunar File Manager"},{id:"thunar-bulk-rename.desktop",name:"Bulk Rename"},{id:"firefox.desktop",name:"Firefox"}]` and pins `["thunar-bulk-rename.desktop"]`, `resolvedPins` has the pinned helper and `availableApps` does not contain the other hidden helper.
- `empty_entries`: with zero entries, `resolvedPins` and `availableApps` are empty and no exception is thrown.

The Python test asserts `DockConfig.qml` contains `property var hiddenAppTokens: [`, `function isHiddenApp(entry)`, all launcher tokens and all dock tokens from the spec, and that `refreshApps()` has separate `allEntries` (pinned resolution) and `visible` (selectable) collections. Both scripts print `<name>=<bool>` and exit nonzero on failure.

- [ ] **Step 2: Run tests to verify they fail**

Run: `python3 /tmp/opencode/dock-filter-assert.py && node /tmp/opencode/dock-filter-logic.js`
Expected: nonzero exit; `isHiddenApp`/token assertions false.

- [ ] **Step 3: Implement the filter in `DockConfig.qml`**

Add `property var hiddenAppTokens` with the exact spec list. Add `function isHiddenApp(entry)` doing a case-insensitive substring match of each token against `String(entry.id)` and `String(entry.name)`. In `refreshApps()`, build `allEntries` from non-`noDisplay` entries, resolve pins against `allEntries` only, build the selectable `visible` subset from `allEntries.filter` semantics implemented with a loop and `!root.isHiddenApp(entry)`, sort it by name, and append it after `resolvedPins`. Do not change `save()`, schema version, or default JSON.

- [ ] **Step 4: Run tests and lint**

Run: `python3 /tmp/opencode/dock-filter-assert.py && node /tmp/opencode/dock-filter-logic.js`
Expected: all cases true. Then run full-tree `qmllint` and expected exit 0, 0 errors, ≤957 warnings.

- [ ] **Step 5: Isolated smoke**

Run `bash /tmp/opencode/hover-dock-smoke.sh` with the live runtime JSONs.
Expected: both cases alive, `IPC_EXIT=0`/`skip`, `CFG_PRESERVED=yes`, `ERR_LINES=0`.

- [ ] **Step 6: Commit**

```bash
git add DockConfig.qml
git commit -m "fix(dock): filter helper apps from the pin list"
```

### Task 2: Local delivery and final verification

**Files:** none (deployment only).

**Interfaces:**
- Consumes: Task 1 commit on `feature/obsidian-glass-refine`.
- Produces: live `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell` fast-forwarded to that commit, no push.

- [ ] **Step 1: Record runtime state**

Run `sha256sum` on `ui-style.json`, `dock-config.json`, `dock-config.default.json`, and `AppLauncher.qml`; record live HEAD.
Expected: hashes stay unchanged across delivery.

- [ ] **Step 2: Fast-forward live checkout**

Run: `git -C "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" merge --ff-only feature/obsidian-glass-refine`
Expected: fast-forward to Task 1 HEAD; no push.

- [ ] **Step 3: Verify parity and safety**

Run `cmp -s` for `DockConfig.qml`, `Dock.qml`, `ControlCenter.qml`, `controlcenter/CCDockPage.qml`, `AppLauncher.qml`, `dock-config.default.json`, `qmldir`; re-check the four hashes from Step 1 and live `git status --short`.
Expected: all `MATCH=yes`, all hashes unchanged, live status shows only the pre-existing untracked runtime files.

- [ ] **Step 4: Commit-free finish**

Record evidence in this plan's SDD ledger and run one whole-branch review before declaring completion. Visual confirmation of the filtered list belongs to the user after restarting Quickshell.
