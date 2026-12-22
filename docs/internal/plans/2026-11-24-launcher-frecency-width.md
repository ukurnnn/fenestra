# Launcher Frecency and Width Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the launcher rank apps by real usage history again and widen its box to 600px (capped to the screen).

**Architecture:** Two isolated edits in `AppLauncher.qml`: switch the usage `FileView` to `preload: true` so `usageTimestamps` is populated at startup, and replace the fixed `width: 420` with a capped 600px width. Ranking logic itself is untouched.

**Tech Stack:** Quickshell QML, QtQuick, `FileView`, `DesktopEntries`, `niri msg --json windows`, `qmllint`, `qs -p`.

**Spec:** `docs/superpowers/specs/2026-11-24-launcher-frecency-width-design.md`

## Global Constraints

- `usageFileView` must use `preload: true`; a `reload()` from `Component.onCompleted` does not populate it in this Quickshell version.
- Keep the ranking contract: user-launched running apps first, then per-app frecency, then alphabetical.
- Do not change `scoreApp()`, `compareApps()`, `entryKeys()`, or `recordLaunch()`.
- Launcher width must be `Math.min(600, parent.width - 80)` — never wider than the screen.
- Verify with `qmllint AppLauncher.qml` and a live temporary `qs -p` instance.
- Leave changes uncommitted, together with the existing uncommitted launcher/theme work, unless the human partner asks otherwise.

## Review Focus

- **Missing or corrupt `usage.json`:** launcher must still open and fall back to alphabetical order. Covered in Task 1 step 5.
- **Running-app detection must remain intact:** after the fix the top entries must still be the windows from `niri msg --json windows` (Firefox, Telegram, Happ, Vesktop, kitty, Glassy Music). Covered in Task 1 step 4.
- **Empty history on a fresh profile:** no crash, scores all zero, no null dereference. Covered in Task 1 step 5.
- **Small screen:** width must clamp instead of overflowing. Covered by the `Math.min(600, parent.width - 80)` expression and Task 2 step 4.
- **Pre-existing unrelated warnings:** `AudioPopup.qml` `streamNodes` TypeErrors are not caused by this change; ignore them, but report if any new QML error appears. Covered in Task 2 step 4.

---

### Task 1: Load usage history so frecency ranks the top apps

**Files:**
- Modify: `AppLauncher.qml` (the `usageFileView` `FileView`, around line 133)

**Interfaces:**
- Consumes: `usageFile` (state path), `defaultUsageFile` (fallback), `usageTimestamps`, `frecencyScore(appId)`.
- Produces: `usageTimestamps` populated at startup; no signature changes.

- [ ] **Step 1: Create an instrumented temporary copy**

```bash
rm -rf /tmp/opencode/qslauncherdbg
cp -a "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" /tmp/opencode/qslauncherdbg
```

Add this function to the existing `IpcHandler` in the temporary copy only:

```qml
function dbgUsage(): string { return JSON.stringify(launcher.usageTimestamps) }
```

- [ ] **Step 2: Run the failing check**

```bash
qs -p /tmp/opencode/qslauncherdbg > /tmp/opencode/qslauncherdbg.log 2>&1 &
sleep 6
qs -p /tmp/opencode/qslauncherdbg ipc call launcher dbgUsage
```

Expected (FAIL): `{}` even though `~/.local/state/quickshell/usage.json` contains firefox/telegram/Happ entries.

- [ ] **Step 3: Implement the minimal fix**

In the real `AppLauncher.qml`, change `usageFileView` from `preload: false` to `preload: true`. Do not touch any other line.

- [ ] **Step 4: Verify the fix with the same instrumented copy**

Copy the fixed file into the temporary config, restart the temporary `qs` instance, and run the same `dbgUsage` call.

Expected (PASS): non-JSON-empty object containing `"firefox"` and at least one other key from `usage.json`.

Additionally add this temporary debug function:

```qml
function dbgTop(): string {
    var out = []
    for (var i = 0; i < Math.min(6, launcher.allApps.length); i++)
        out.push(launcher.allApps[i].name)
    return JSON.stringify(out)
}
```

Expected: the first entries are the six windows currently reported by `niri msg --json windows`, with Firefox first (it has the highest frecency score).

- [ ] **Step 5: Verify fallback behavior**

Move `~/.local/state/quickshell/usage.json` aside temporarily, restart the temporary instance, and confirm the launcher still loads apps without errors, then restore the file.

- [ ] **Step 6: Lint**

```bash
qmllint AppLauncher.qml
```

Expected: no new errors; only pre-existing warnings.

- [ ] **Step 7: Clean up**

Kill the temporary `qs` instance and delete `/tmp/opencode/qslauncherdbg*`.

---

### Task 2: Widen the launcher box

**Files:**
- Modify: `AppLauncher.qml` (`launcherBox.width`, around line 552)

**Interfaces:**
- Consumes: `parent.width` of the full-screen overlay.
- Produces: `launcherBox.width` of 600 on a 1920px-wide display, capped on smaller displays.

- [ ] **Step 1: Record the current width in the instrumented copy**

In a fresh temporary copy, add to `IpcHandler`:

```qml
function dbgWidth(): real { return launcherBox.width }
```

- [ ] **Step 2: Run the failing check**

Launch the temporary instance and call `qs -p /tmp/opencode/qslauncherdbg ipc call launcher dbgWidth`.

Expected (FAIL against the goal): `420`.

- [ ] **Step 3: Implement the width change**

In the real `AppLauncher.qml`, replace `width: 420` with:

```qml
width: Math.min(600, parent.width - 80)
```

inside `launcherBox`. Do not change height, anchors, or margins.

- [ ] **Step 4: Verify**

Copy the updated file into the temporary config, restart, then call
`launcher toggle` to make the launcher visible before running `dbgWidth`.

Expected (PASS): `600` while visible on the current 1920x1080 output. While the
launcher is hidden, `PanelWindow`'s content item reports `parent.width === 0`, so
the same binding legitimately evaluates to `-80`; the box is invisible in that
state (height 0, negative bottom margin), so this is not a failure. Confirm
`qs -p` logs contain no new QML errors beyond the known `AudioPopup.qml`
`streamNodes` warnings.

- [ ] **Step 5: Lint and clean up**

```bash
qmllint AppLauncher.qml
kill $(cat /tmp/opencode/qslauncherdbg.pid)
rm -rf /tmp/opencode/qslauncherdbg /tmp/opencode/qslauncherdbg.log /tmp/opencode/qslauncherdbg.pid
```

Expected: no new lint errors; no temporary instance left running.

---
