# Tech-debt Cleanup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Resolve the five deferred minors from the obsidian-glass refinement ledger with two small code changes and an accurate ledger entry.

**Architecture:** The existing worktree already holds the refinement branch at `3f607fd`, and the live config at `~/.config/quickshell` is fast-forwarded to the same commit. Keep that pattern: make focused commits in the worktree, verify, then fast-forward the live `master` locally. No runtime configuration is rewritten.

**Tech Stack:** Qt Quick / QML, Quickshell, `qmllint`, Python structural assertions, isolated `qs` smoke scripts.

**Spec:** `docs/superpowers/specs/2026-11-25-tech-debt-cleanup-design.md`

## Global Constraints

- No visual, geometry, blur, IPC, module-order, or control-center changes.
- Do not modify runtime `ui-style.json` or any other runtime config.
- Do not push. Merge into the live repo with `git merge --ff-only` only.
- Keep `glassShadow` as `readonly`; keep all other presets and slider behavior unchanged.
- Existing baseline: full-tree `qmllint` exits 0 with 956 warnings and 0 errors.

## Review Focus

- Fractional z-index could change stacking: the rim must stay above the glow, below the sheen and content — pinned by Task 1 structural checks.
- A consumer might reference `NotificationCenter.bgColor` outside the repo — pinned by Task 2 full-repo search.
- Removing a QML property could break startup — pinned by Task 3 isolated startup smoke.
- Isolated smoke runs might mutate the copied runtime config — pinned by the `CFG_PRESERVED=yes` assertion in Task 3.
- Worktree edits could again fail to reach the shell that actually runs — pinned by Task 3 byte comparison and `git rev-parse` on both paths.

---

### Task 1: Normalize rim z-index

**Files:**
- Modify: `GlassSurface.qml:107`
- Test: `/tmp/opencode/tech-debt-assert.py`

**Interfaces:**
- Consumes: layer comments `// 3. Soft top highlight`, `// 1 px top inset rim`, `// 4. Clipped diagonal sheen`, `// 5. Consumer content` and their current z values 3 / 3.5 / 4 / 5.
- Produces: rim at `z: 3`; glow at `z: 3` declared earlier; sheen `z: 4`; content `z: 5`. Task 2 appends checks to the same test script.

- [ ] **Step 1: Write the failing test** at `/tmp/opencode/tech-debt-assert.py`:

```python
#!/usr/bin/env python3
from pathlib import Path
import sys

root = Path.cwd()  # Run this check from the root of the worktree under test.
g = (root / "GlassSurface.qml").read_text()
glow = g[g.index("// 3. Soft top highlight"):g.index("// 1 px top inset rim")]
rim = g[g.index("// 1 px top inset rim"):g.index("// 4. Clipped diagonal sheen")]
sheen = g[g.index("// 4. Clipped diagonal sheen"):g.index("// 5. Consumer content")]
content = g[g.index("// 5. Consumer content"):]

checks = {
    "no_fractional_z": "z: 3.5" not in g,
    "rim_z_is_3": "z: 3" in rim,
    "glow_z_is_3": "z: 3" in glow,
    "sheen_z_is_4": "z: 4" in sheen,
    "content_z_is_5": "z: 5" in content,
    "rim_after_glow": g.index("// 1 px top inset rim") > g.index("// 3. Soft top highlight"),
}

for name, ok in checks.items():
    print(f"{name}={ok}")
sys.exit(0 if all(checks.values()) else 1)
```

- [ ] **Step 2: Run it to verify it fails**

Run: `python3 /tmp/opencode/tech-debt-assert.py`
Expected: `no_fractional_z=False`, `rim_z_is_3=False`, exit 1.

- [ ] **Step 3: Change the rim z-index in `GlassSurface.qml`**

In the rim layer (comment `// 1 px top inset rim line, obsidian preset only`), replace `z: 3.5` with `z: 3`. Change no other property: the rim remains declared after the glow, so it still paints above it.

- [ ] **Step 4: Run the test and targeted lint**

Run: `python3 /tmp/opencode/tech-debt-assert.py; echo RC=$?; qmllint GlassSurface.qml; echo LINT=$?`
Expected: all checks `True`, `RC=0`, `LINT=0`.

- [ ] **Step 5: Commit**

```bash
git add GlassSurface.qml && git commit -m "refactor(glass): use integer z-index for rim layer"
```

### Task 2: Remove dead property and close ledger minors

**Files:**
- Modify: `NotificationCenter.qml:25`
- Modify: `.superpowers/sdd/2026-11-25-obsidian-glass-refine/progress.md:81`
- Test: `/tmp/opencode/tech-debt-assert.py` (append to the script from Task 1)

**Interfaces:**
- Consumes: the `checks` dict and final `sys.exit` line of the Task 1 script.
- Produces: no `bgColor` anywhere in the repo; ledger section `## Final triage (2026-11-25)` replacing the `Handoff minors` line.

- [ ] **Step 1: Append the failing checks to the test script**

Replace the final `sys.exit(...)` line of `/tmp/opencode/tech-debt-assert.py` with:

```python
n = (root / "NotificationCenter.qml").read_text()
p = (root / ".superpowers/sdd/2026-11-25-obsidian-glass-refine/progress.md").read_text()
refs = [str(f) for f in root.rglob("*.qml") if "bgColor" in f.read_text()]

checks.update({
    "no_bgcolor_declaration": "bgColor" not in n,
    "no_bgcolor_references": refs == [],
    "other_colors_kept": all(k in n for k in ("surfaceColor", "fgColor", "accentColor")),
    "ledger_triage": ("## Final triage (2026-11-25)" in p
                      and "glassShadow stays `readonly`" in p
                      and "task-1-report.md" in p
                      and "Region.radius" in p),
    "no_stale_minors_line": "Handoff minors:" not in p,
})

for name, ok in checks.items():
    print(f"{name}={ok}")
sys.exit(0 if all(checks.values()) else 1)
```

- [ ] **Step 2: Run it to verify it fails**

Run: `python3 /tmp/opencode/tech-debt-assert.py`
Expected: `no_bgcolor_declaration=False`, `no_bgcolor_references` lists `NotificationCenter.qml`, `ledger_triage=False`, exit 1. Task 1 checks remain `True`.

- [ ] **Step 3: Delete the unused property**

Remove exactly `    property color bgColor: "#1e1e2e"` from `NotificationCenter.qml:25`. Leave `surfaceColor`, `fgColor`, and `accentColor` untouched.

- [ ] **Step 4: Replace the stale ledger line**

Replace `- Handoff minors: ...visual confirmation pending from user.` in the progress file with:

```markdown
## Final triage (2026-11-25)

- Resolved: rim `z: 3.5` → `z: 3` (same z as glow; declaration order keeps rim above glow, both below sheen `z: 4` and content `z: 5`).
- Closed: `glassShadow` stays `readonly` — it is a derived token with no assigners; the modifier is intentional.
- Closed: `task-1-report.md` is not tracked in the repo or live config; it was a workspace artifact, so no file to fix.
- Resolved: removed unused `NotificationCenter.bgColor`; the other three color properties remain in use.
- Closed: `Region.radius` is `qint32` in Quickshell upstream (`src/core/region.hpp`); all radii in use are whole numbers, so no code change is possible or needed here.
- Visual confirmation of the refinement was given by the user ("норм").
```

- [ ] **Step 5: Run the test and targeted lint**

Run: `python3 /tmp/opencode/tech-debt-assert.py; echo RC=$?; qmllint NotificationCenter.qml; echo LINT=$?`
Expected: all checks `True`, `RC=0`, `LINT=0`.

- [ ] **Step 6: Commit**

```bash
git add NotificationCenter.qml .superpowers/sdd/2026-11-25-obsidian-glass-refine/progress.md && git commit -m "chore: drop dead property and close refinement ledger"
```

### Task 3: Verify and deliver locally

**Files:** none (local fast-forward merge only).

**Interfaces:**
- Consumes: the two commits from Tasks 1 and 2 on `feature/obsidian-glass-refine`.
- Produces: live `~/.config/quickshell` `master` at the new branch tip, no push.

- [ ] **Step 1: Full-tree lint and structural test**

Run in the worktree:
```bash
find . -path ./.git -prune -o -name '*.qml' -print0 | xargs -0 qmllint > /tmp/opencode/tech-debt-lint.txt 2>&1
printf 'EXIT=%s ERRORS=%s WARNINGS=%s\n' "$?" "$(grep -c 'Error:' /tmp/opencode/tech-debt-lint.txt || true)" "$(grep -c 'Warning:' /tmp/opencode/tech-debt-lint.txt || true)"
python3 /tmp/opencode/tech-debt-assert.py
```
Expected: `EXIT=0`, `ERRORS=0`, `WARNINGS=956`, structural test exit 0.

- [ ] **Step 2: Isolated smoke**

Run: `bash /tmp/opencode/glow-islands-smoke.sh` and `bash /tmp/opencode/task6b-smoke.sh`
Expected: `ALIVE_BEFORE=yes ALIVE_AFTER=yes IPC_EXIT=0`, `BAR_STYLE=islands`; second script `IPC_EXIT=0` and `CFG_PRESERVED=yes`. No new startup errors.

- [ ] **Step 3: Fast-forward the live config**

```bash
git -C "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" merge --ff-only feature/obsidian-glass-refine
```

Expected: fast-forward to the new branch tip, no conflicts, no push.

- [ ] **Step 4: Confirm live sync and clean tree**

```bash
cmp -s "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/GlassSurface.qml" GlassSurface.qml && echo GLASSSURFACE_MATCH=yes
cmp -s "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/NotificationCenter.qml" NotificationCenter.qml && echo NOTIFICATIONCENTER_MATCH=yes
printf 'LIVE_HEAD=%s WORKTREE_HEAD=%s\n' "$(git -C "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" rev-parse --short HEAD)" "$(git rev-parse --short HEAD)"
git -C "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" status --short
```
Expected: both `*_MATCH=yes`, identical short HEADs, status shows only the known untracked ui-style backups.

- [ ] **Step 5: Report the result**

Tell the user the two changes, the verification results, the new live HEAD, that no runtime config was touched, and that no push was made. A Quickshell restart is needed before the visual state reflects the new code.
