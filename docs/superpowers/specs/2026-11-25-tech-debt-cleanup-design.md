# Tech-debt cleanup design (2026-11-25)

## Context

`.superpowers/sdd/2026-11-25-obsidian-glass-refine/progress.md` lists five
"handoff minors" left after the obsidian-glass refinement. Before changing
anything, each was verified against the current worktree:

| Minor | Verified state | Action |
| --- | --- | --- |
| `z: 3.5` on the rim layer | Real, `GlassSurface.qml:107`. `z` is `real`, so legal, but unconventional. | Change to `z: 3` |
| `glassShadow` became `readonly` | Real, `Theme.qml:297`. It is a derived token computed from other properties; no consumer assigns to it. | Keep `readonly`, close with rationale |
| Stale text in `task-1-report.md` | The file is not in the repo or in the live config; it was a subagent workspace artifact. | Close as not applicable |
| Unused `NotificationCenter.bgColor` | `NotificationCenter.qml:25`; no references anywhere in the repo. The other three color properties are used. | Remove the property |
| `Region.radius: int` floors fractional radii | Confirmed upstream: `qint32` in `quickshell/src/core/region.hpp`. All radii used today are whole numbers (0, 14, 16, 20). | Close as an upstream constraint, no code change |

## Decisions

1. **Rim z-index.** Set the rim to `z: 3`, the same as the glow. The rim is
   declared after the glow, so it still paints above it; both stay below the
   sheen (`z: 4`) and consumer content (`z: 5`). Painting order is unchanged.
   No fractional z remains.

2. **Remove the dead property.** Delete `property color bgColor: "#1e1e2e"`
   from `NotificationCenter.qml`. No external consumer exists, verified by a
   full-repo search.

3. **Close the three non-issues in `progress.md`.** Replace the aggregate
   "Handoff minors" line with a short resolution list recording the evidence
   above, so the ledger stops carrying items that need no code change.

## Non-goals

- No visual, geometry, blur, IPC, module-order, or control-center changes.
- No changes to runtime `ui-style.json` or any runtime config.
- No push. As before, the worktree commit is merged locally into the live
  `~/.config/quickshell` `master` with `--ff-only` after verification.

## Verification

- Targeted and full-tree `qmllint` (expect the known baseline of 956 warnings,
  0 errors).
- Structural assertions: no `z: 3.5`, no `bgColor` in `NotificationCenter.qml`,
  existing z order intact, progress ledger contains the resolution list.
- Isolated smoke: `glassEnabled:false` and `islands` style, shell alive before
  and after, IPC exit 0, config preserved.
- After local fast-forward merge: installed `GlassSurface.qml` byte-identical
  to the worktree copy, live tree clean apart from known untracked backups.

## Risks

- Changing `z` could alter stacking if declaration order were reversed; it is
  not, and the structural assertion checks both values and order.
- Removing a public-looking QML property could break an external consumer;
  full-repo search shows none, and the smoke run covers startup.
