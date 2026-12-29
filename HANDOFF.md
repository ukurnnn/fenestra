# Fenestra Installer 2.1 · codex/installer-2.0

Worktree `~/fenestra-installer-2`. Original local tip `18d1050` is retained at `codex/installer-2.0-before-2.1`. Rebased the twelve Installer 2.0 commits onto `origin/master` at `2bcbfe4c37d8e10b399e3793dd08baa4198bb10f` (PR #61). The rebased tip before 2.1 was `11a02fe`. All twelve patches matched in `git range-diff`. Dock, its overflow test, the Gallery assets and screenshot index match PR #61. No push, pull request, merge or release.

## Changes

| Commit | Scope |
| --- | --- |
| `72d2eee` | Verify exact historic Greeter payloads, ownership, permissions and Polkit contents. Add a root-owned manifest, private staging, a persistent transaction journal, backups, history, rollback and recovery. |
| `55c132a` | Bind the Installer 2.1 CLI and wizard review to SHA-256 hashes of installer code, selected payloads, recovery trees and snippet inputs. Check inputs after consent and package commands, then verify staged files before publication. |
| `4ef2ee0` | Update the install and diagnostics guides and document [TTY recovery](greeter/README.md#recover-from-a-tty). |

## Verification for 2.1

**One isolated entry-point scenario passed.** `test_installer.InstallerTests.test_reviewed_entry_point_migrates_greeter_and_existing_copy` ran the actual Bash preview and approved apply from a temporary checkout. It migrated the old root-owned Greeter 2.0 layout, passed frozen bytes through a fake sudo to the isolated Python worker, preserved the language override and retained the replaced shell in recovery. HOME, XDG paths, the mock system tree, identity mapping and command allowlist were private. The later privileged preflight and extra launcher checks were exercised separately. A focused check of the final Bash plan and verification functions accepted Greeter alone and rejected a changed Polkit input before sudo or writes.

**25 targeted unittest cases passed** on the final implementation.

* `test_greeter_deployment` (17) covered clean install, no-op repeat, upgrade, removal, rollback, v0.4.1 files from Git, simulated greeter:greeter and root:root ownership, hidden rules, foreign content, links, source and destination substitution, corrupt backups and stale plans. The failure matrix injected errors at all 14 file writes and four renames on both clean and occupied paths. Handled failures restored the original inodes. Three disposable children were killed with SIGKILL after journal publication, Greeter publication and Polkit publication. Recovery reconstructed each state from disk. A changed legacy file through an open descriptor blocked unsafe recovery.
* `test_installer_manifest` (6) covered release names, file boundaries, modes, stamps, substituted links and staging helpers, stale recovery, full snippet sources, linked settings and profile preservation.
* `test_maintenance.MaintenanceTests.test_roundtrip` and `test_shell_updates.InstallationIdentity.test_maintenance_exchange_stamps_staged_revision` passed. Bash syntax, Python 3.10 syntax parsing of changed modules and `git diff --check` passed. ShellCheck was unavailable. Full CI still requires separate permission.

## Recovery and limits

From a trusted checkout on a TTY, run `./greeter/deploy.sh --history`. Use `--recover` for a pending journal or `--rollback backup-…` for a completed deployment that matches the current pair. Recheck with `./install.sh --greeter --dry-run`. Keep the old login method available. If validation fails, retain the journal and both trees for inspection. Do not remove unknown files or bypass the manifest. The shell's `./install.sh --rollback fenestra-recovery-…` is independent.

* Each system rename is atomic. The two paths can briefly show different versions. Recovery requires Linux renameat2 support and a shared filesystem for both paths and the private store. Persistent I/O errors, unexpected modifications or a lost backup can require manual repair. A kill before journal publication can leave private staging debris. Backups have no automatic expiry.
* Only exact supported releases and verified managed deployments migrate. The checkout must be trusted. The hashes detect drift between review and publication and do not authenticate the publisher. A link continues to follow later checkout edits. Runtime settings are preserved separately from release hashing. Package manager actions, shell exchange, snippets and system login deployment have separate recovery boundaries.
* No actual root privileges, host /etc, PAM, service changes, packages, login, graphical session, Niri or wallpaper operations were used for deployment tests. Live authentication, real sudo policy, reboot, hardware and power-loss behavior remain unverified.

---

# Fenestra Installer 2.0 · original handoff before rebase

Base origin/master e9e3c22f96ddbd620a2d37371f0f3a80850b9916. Separate worktree. No installs on the host, session changes, push, merge or release.

## Delivered

| Commit | Scope |
| --- | --- |
| `7b8ddc8` | Reuse maintenance staging, updater lock, recovery slots and IPC readiness. Pin the reviewed snapshot. |
| `e6dc075` | Greeter plan, occupied-path checks, root-owned deployment and no Polkit restart. |
| `f71f847` | Read-only `./fenestra doctor [--json]` with bounded checks and repair suggestions. |
| `1efa97e` | Bash module and file planner, exclusive snippets, repeat-copy migration and explicit permissions. |
| `f60d17e` | Native RU/EN terminal wizard, Pacman transaction preview and reviewed plan digest. |
| `b49ba73` | Isolated PTY and CLI coverage, real v0.4.1 archive, failure paths and rollback. |
| `1ecd96d` | Track the detached child through launch and exit. On this host Quickshell 0.3.2 with `-d` retained its instance lock after IPC quit. |
| `069c7e1` | Check locks, running instances and Greeter prerequisites. Fix plain-mode progress and ShellCheck warnings. |
| `640f442` | Russian keyboard shortcuts and stale plan rejection. |
| `7aa6c4b` | README, diagnostics guide and three real Kitty captures in `docs/screenshots/installer-*.png`. |

## Verification

71 distinct isolated Python tests passed across `test_installer`, `test_maintenance`, `test_diagnostics`, `test_in_shell_update` and `test_shell_updates`. The initial 70-case run had two failures. The old stamp fixture lacked the planner modules and the occupied-link dry-run now reports a conflict. Both tests passed on targeted reruns. Added a 71st test for changing release contents after review. The full project suite was not run.

The v0.4.1 test extracted `git archive 34ac7080b6a07977a6caa22e909494273655114e shell` from local history. It verified settings migration, preservation of a custom file in recovery, repeat copy and rollback. It skips in shallow clones without that commit. Exchange tests require GNU mv with both exchange flags. Other cases cover termination before and after exchange, failed publication, malformed JSON, missing tools, linked settings, package alternatives, per-action consent, keyboard cancellation and both session selectors. ShellCheck 0.11.0 at CI warning level, Bash syntax and `git diff --check` passed.

Two additional `test_in_shell_update_ipc.RealUpdaterTests` passed on a private headless Sway output with a separate D-Bus, runtime and HOME. Verified real restart, manual rollback and recovery after invalid QML. Also exercised the complete terminal `--update --verify-launch` and `--rollback --verify-launch` commands on a minimal Quickshell IPC fixture. Both answered IPC and retained the language override. The Kitty screenshots use simulated Niri and package/service states. Niri and Hyprland selectors and snippets were tested with fixtures.

## Operational boundaries

No real sudo, package installation, login manager deployment, authentication, system service changes or hardware session tests. Package manager hooks and AUR builds can extend their transaction. Review those prompts separately. Recovery exchanges cover the shell tree only. Snippets require manual merging. Launch verification is optional and leaves a successful launch running. Use the checkout's `./fenestra doctor` after reverting to a version that predates the command. Do not remove the original checkout of a linked installation.

# Greeter + Lock Screen 2.0 · codex/greeter-lock-2

Based on origin/master 375c9154fbce5bbc0d5c9e6d3e9e82bcc8ef4eae. Worktree only. No installation, live session changes, merge or release.

## 1. Login surface · f9967a9

Shared static backdrop, brand and seat keyboard observer. Greeter keeps its own validated palette, challenge flow, session selection and hold-to-confirm power actions. GREETER_STYLE selects glass (default), material or classic. GREETER_REDUCED_MOTION=1 disables visual motion. Optional UPower and Networking providers load asynchronously. Only a link state is displayed. The top keyboard indicator changes the host layout, independent of the after-login selector.

Five isolated tests passed including rejection, cancellation, visible and secret challenges, session argv and both launcher branches. Baseline on a private 1600×900 headless Sway output with Qt software rendering, from qs spawn to the first non-null Wayland buffer commit, seven fresh profiles after one warm-up per entry. Greeter 186.0 ms median, LockScreen 281.6 ms. These timings exclude compositor startup, shell preflight and authentication.

## 2. Display inheritance and hotplug · 1f3c669

Separate --sync-displays opt-in. The desktop publishes active compositor modes at startup and after output geometry changes. Use --refresh-displays for a refresh-only change. Reading and writing reuse the palette owner, size, link and atomic replacement checks. Temporary KDL and Lua only request a mode, scale and transform on named outputs. No output-off or position directives. A single input panel moves between screens and discards responses on transfer.

Five display tests passed, including 164998 mHz, all transforms via niri validate, unplug, malformed snapshots and file trust. Eleven existing palette tests passed including isolated IPC. Login still completed the mock challenge flow. Disabling the first of two headless outputs revealed a visibility loop on a passive panel. Binding to its model screen fixed the warning and the form stayed available on the remaining output. Hardware refresh negotiation is untested.

## 3. Secure lock input and resume · 9d0422f

The existing WlSessionLock and LockAuth retain exclusive control. Each field holds only its own text, masks immediately and clears on focus loss or submit. Input requires compositor confirmation. The login1 PrepareForSleep observer expires submitted attempts and resets focus on resume. The keyboard indicator and Ctrl+Space use the current compositor, without synthesizing input. Added the display publisher to the shell module manifest.

All seven targeted lock checks passed, including six visual fixtures. A strengthened headless Sway test also passed with a keyboard event counter behind the secure surface, a deliberately delayed successful PAM result across simulated sleep, a partial response discarded on wake and a fresh successful retry. Fixture policy only. The real Niri 26.04 and Hyprland 0.57.2 nested hosts each confirmed secure lock, EN to RU in Greeter and RU to EN in LockScreen. Hyprland accepted the generated Lua output rule with no config errors. No machine suspend was requested.

## 4. Startup, idle rendering and compact layouts · 852ca91

Switched the already custom greeter controls to Qt Quick Templates, loaded the decorative background asynchronously and folded the unchanged wallpaper lookup into the palette reader. The lock only needs a TextInput. Both surfaces use static carets. A short viewport now moves the time into the header. The lock backdrop uses final palette roles so that a theme transition does not animate the full-screen gradients.

In six idle seconds, Greeter buffer submissions fell from 13 to zero. Lock stayed at zero between minute changes. Software rendering uses more memory for the new lock backdrop. At 1920×1080 sampled RSS was about 135 MiB before and 143–144 MiB with the static colors. An SVG experiment used more memory and was discarded. Verified keyboard selection in the popup, compact 1024×768 at 150 percent, secure input and retry after the control changes.

## 5. Final verification

29 distinct targeted unittest cases passed over the stages (6 displays, 5 login auth and portability, 11 palette and 7 lock). The additional CLI fixture goes from a synthetic Niri response to an owner-checked snapshot and the actual temporary host configs, including cleanup. A separate private QML publisher run refreshed the output list from two to one on geometry change. Bash syntax and git diff whitespace checks passed. No full-suite run.

| 1600×900, headless Sway 1.12 / Qt software | 375c915 | Branch |
| --- | ---: | ---: |
| Greeter first Wayland buffer, median | 191.7 ms | 191.7 ms |
| Lock first Wayland buffer, median | 287.6 ms | 278.9 ms |

Paired comparisons alternate versions with fresh HOME/XDG directories, one warm-up and seven measured launches per version. Timed from qs process creation to the first non-null buffer commit using client protocol logs. These are local first-frame timings. They exclude the host, PAM preflight and authentication. Real boot and GPU results can differ.

- Captured both surfaces in Glass 1280×720 at 100%, light Material UI 1600×900 at 125%, and Classic 1024×768 at 150%. The latter two used reduced motion. Account, layout, charge and network indicators were fixtures.
- A disconnected Greeter screen cleared the typed response. Input continued on the remaining output, including after reconnection. Nested Hyprland maintained both lock flags during a 1 → 2 → 1 output change. Nested Niri was a single virtual output.
- One Sway hot-unplug run terminated the locker with a Wayland surface dimension mismatch. It did not reproduce in six subsequent disconnect/reconnect cycles on the branch or six on the base. Treat this as unresolved. Keep the compositor lock fail-closed. No simulated unlock or ordinary-window fallback is provided.
- No physical DP refresh negotiation, real system suspend or production credentials were tested. Display publishing remains disabled without explicit consent. See greeter/README.md for the refresh-only update and docs/CONFIGURATION.md for resume behavior.

---

# Fenestra 0.5.0 — codex/fenestra-050-studio

Base ff499ee (#58), includes 0875e20 (#57) and aad368f (master). Each section names its code commit. Verification uses isolated HOME/XDG, D-Bus and headless Wayland. No release or merge.

## Back up theme hooks and offer one-shot exports alongside sync · 9148a6589aef0936ec33d1cf7b95b6f6e89d8a63

Stage 1. Private content-addressed backups, separate configured vs installed detection, XDG exports, Alacritty TOML, filtered cards and one-shot action. 15 tests passed (test_app_theme_sync + test_app_theme_sync_ipc), including real Kitty/Neovim parsers, backup conflict and palette follow. Browser activation remains manual, no live browser profiles tested. Next: Studio history, alignment and reset.

## Add reversible Studio edits, panel edge drops and live guides · cc1ac0bb9750cad7137a455122b95b08ac4442f7

Stage 2. Bounded delta history, per-item geometry reset, bar/dock edge drag, distances and guide lines. 6 checks passed (map edit including fractional scale and panel undo, inspector and grid math). Preview captured on 1440x900 Sway. Panel marks still approximate group lengths. History is session-local. Next: launcher permissions and ranking.

## Scope launcher search to explicit grants and rank combined results · b11f4e3d1061774fbc26b215c5811e2a9b21866b

Stage 3. Local folder grants and revocation via /, opt-in clipboard, bounded name search, combined actions, escaped highlights, non-contiguous matching, paging and secondary actions. 8 tests passed (launcher files, catalog, roadmap incl. 26 QML assertions, freshness). No continuous file index. Queries may be partial at traversal budget. Next: dock geometry and window controls.

## Magnify dock artwork continuously over stable input cells · 4d6ba4ba600dc816c56cb4659d17ca2bc3c35491

Stage 4. Cosine falloff, integrated displacement, fixed cell hitboxes and edge origins. Added persisted strength/radius/speed, reduced motion gating, running counts, right-click menu and a single-frame exact-toplevel preview with list fallback. Tests passed: dock, overflow drag/wheel, picker, and 4-edge zoom/midpoint/reduced-motion/menu. 72 rendered frames captured with QtTest on Sway. No live compatible toplevel capture confirmed. Next: desktop activities, feedback and keyboard behavior.

## Surface active capture, wireless results and contextual bar hints · 973491b4f9caddbf3e4f1f86052e8d88c4f6b829

Stage 5. Passive delayed hints, network shortcut and rail volume wheel, activity-driven notch height, PipeWire input link filtering, OSD for network/Bluetooth and delayed busy status. 15 checks passed across network, sound/OSD, popup policy, island, keyboard, notch and feedback. Keyboard tests required a wtype seat. Island fixture now seeds shipped order rather than inheriting ignored files. Device state synthetic, no physical pairing/recording. Next: verify old updater, glass and process metrics.

## Recover pre-import snapshots left behind by the v0.4.1 updater · 9a153e2909e9ca4f07847b9351dd3fd56bfcac30

Stage 6 in progress. One-time recovery gated by old revision, current marker, validated rollback slot and idle updater. 38 updater/settings/maintenance tests passed, including synthetic follow-up recovery. Pending: exercise actual v0.4.1 GUI, CI, rendering and measurements.

## Project measured panel bounds and fix capture, keyboard and search behavior · 2a2e8d0f672cc47cd4e8a8711e7b0dad8110881b

Stage 6. Use the actual dock and bar rectangles on the Studio map, including the revealed position while hidden. Island groups remain schematic. Restore the first keyboard toggle, check both Dock switches, drop the sample login path, compact filtered results and restrict pointer input to the launcher surface. Preserve keyboard exclusivity until the launcher closes. A real Kitty window under nested Hyprland exposed keystrokes reaching the underlying terminal with OnDemand. Retested with a combined app and approved file query. Confirmed one actual ScreencopyView frame (hasContent) and fixed early capture and indicator teardown warnings. The preview is optional and identification must be unique. Offscreen pins skip zoom motion. Real pw-record reported isSink=false on the input stream. Use link direction and track the source too. A private PipeWire server using a null Audio/Source gave false, true, false, true, false for idle, record, mute, unmute and stop. A virtual node without an audio interface is excluded. No hardware microphone, Bluetooth pairing or system network was used.

Checks after changes. The four map tests, inspector and five overflow/zoom tests passed, including comparing projected dimensions with the enabled dock. Shipped defaults disable it, so the projection test enables it explicitly. Feedback, launcher roadmap, portability, shortcut and two-switch legibility checks passed. An extra clean-tree 1440×900 keyboard run timed out cancelling a Theme Studio preview. Isolated 1280×720 with the CI frame capture and the regular local run passed. Check GitHub Tests on the corrected branch. The first run on f088b4b caught the login path, Studio button order and a stale one-switch count.

Upgrade evidence on f088b4bebd79148a814a39fc0e154444fc752596. Started archived v0.4.1 (34ac7080b6a07977a6caa22e909494273655114e) in a fresh HOME, used the Shell updates page and wtype to confirm. Only the read-only discovery response was simulated and Git fetched the candidate from a local mirror. The old apply worker matched the tag byte-for-byte (SHA-256 be985442baee5533899d9a9213bfd2086ab590124e9292b180bab3e4ed9d6a5a). Checked the restarted GUI, revision marker, done state, importsRestored, dock edge/size, widget placement/grid and bar edge/style. Compared the saved profile, bar-config.json.bak and .before-import-first/widget-config.json byte-for-byte with the recovery slot. No manual copying after install.

[Native QA run 52219967579](https://github.com/ukurnnn/fenestra/actions/runs/52219967579) passed on f088b4b. The nested fenestra-liquid-glass-v2 build ran nine optics checks, including 192 edge and 192 floating samples at two scales. Measured normal shifts of +8/-12 px, +12/-12 px fullscreen and +8/-12 px after restore. Both the motion and fallback jobs passed. Also opened the shell on ordinary nested Niri and Hyprland. The final UI edits do not change the compositor patch.

### Short local comparison

Quickshell process on Sway headless 1440×900 at 60 Hz. Material, seven 48 px pins, same stubs, separate archived trees. One run per cell, 3 s warm-up, 10 s idle then 1 s settling and 7 s of QtTest pointer sweeps at about 30 Hz. CPU is user plus system time as percent of one core. PSS and RSS are median MiB from smaps_rollup sampled every 250 ms. Both outputs were virtual. The second used the real RX 590 GME render node for Sway and Qt Quick. No physical display session was measured.

| Renderer and load | CPU ff499ee → f088b4b | PSS | RSS |
| --- | ---: | ---: | ---: |
| Software idle | 1.60 → 1.40 | 140.86 → 149.99 | 209.23 → 219.18 |
| Software sweep | 4.28 → 6.71 | 137.52 → 140.43 | 204.02 → 208.85 |
| GPU idle | 4.80 → 2.50 | 257.19 → 243.43 | 401.37 → 391.40 |
| GPU sweep | 7.14 → 8.14 | 255.75 → 239.54 | 403.71 → 387.67 |

Interaction costs more CPU with magnification. Short runs include noise. Next, verify branch CI and capture the final permission and focus flow. Manual follow-up covers browser activation, physical peripherals and a physical multi-display session. No merge or release.

## Follow actual bar cells and scroll clipping in Layout Studio · 826e3ec36d77f3b80bc92dbedff0372a9d97e3d4

Stage 2 follow-up from final inspection. Removed the last fixed-length section markers. Horizontal, vertical and overflow views now project each visible module, using the real parent transform and viewport. The map releases its transform watchers when it is offscreen. The panel test covers four edges, hidden modules and a genuinely scrolled 150% bar. All six layout map and inspector tests passed on a clean private 1280×720 output, including an output switch and 1.25 scale. The new projection test also passed at 1440×900. Real Ctrl+Z and Ctrl+Y via wtype restored the original corner and then the precise dragged rectangle. Next, exercise the tagged GUI with a snapshot created by its actual settings importer.

## Exercise the tagged GUI updater with genuine pre-import snapshots · aef217e975d427f752a0577620958b565f71b255

Stage 6. Added an opt-in historical upgrade test and documented it alongside the dock settings. The test passed against 4e260c3237b487a122edf0780c33109b04245b43, the final shell tree. In the archived v0.4.1 copy the original importer generated a fresh .before-import-* snapshot for bar, widget and dock settings. The actual old GUI took wtype confirmation, its detached apply worker had the archive hash, and the settings page reopened in the new shell. Both the new snapshot and the retained slot matched all three pre-import files byte-for-byte, and the current preferences retained the imported values. The test supplies local data to the installed revision checker and redirects Git to a private file-only mirror. No published version or remote master was changed.

Other verification on 87ea028, before the final map-only adjustment. [GitHub Tests](https://github.com/ukurnnn/fenestra/actions/runs/52221850368) passed 247 regular cases with 193 skips and 156 overlay cases with 14 skips. Lint and [Glass fallback and motion](https://github.com/ukurnnn/fenestra/actions/runs/52221850412) passed. The previously intermittent Theme Studio Cancel sequence also passed at 1440×900 in isolation. Real GTK 3 and 4 parsed both CSS hooks and their originals survived rollback. The Chromium packer accepted its manifest offline. Checked all 15 Firefox color names with the installed browser schema and loaded the Alacritty TOML. Both browser activations remain manual. The keyboard grant, combined search, copy-path and revoke flow passed. Nested ordinary Niri displayed a passive error OSD over a fullscreen Qt client. Wayland keyboard leave and enter events confirmed focus returning after closing the launcher.

The 48 style × palette × edge × text-scale cases passed. The 64 bar contrast samples had a 6.27 to 1 minimum for clock text. Private PipeWire default device switching, volume, mute and FFmpeg capture validation passed. A disconnected temporary D-Bus initially prevented default selection. A fresh private bus resolved it. Notification redaction passed. Actual Matugen preview and apply also passed with a temporary image and a fixture-only wallpaper daemon.

Rechecked the performance sample after the last dock and microphone edits using the method above. Compare these readings against ff499ee. The subsequent Studio projection is mounted only while its page and map are visible.

| Load | CPU % | PSS MiB | RSS MiB |
| --- | ---: | ---: | ---: |
| Software idle | 1.60 | 143.84 | 219.16 |
| Software sweep | 6.57 | 135.95 | 208.56 |
| RX 590 idle | 3.20 | 248.84 | 397.66 |
| RX 590 sweep | 8.42 | 252.68 | 401.70 |

Next, verify CI at the branch tip. A physical multi-output session, physical wireless devices and browser-profile activation remain outside the isolated checks. Keep release and merge manual.

## Multi-monitor 2.0 · codex/multi-monitor-2.0

Worktree `~/fenestra-multimonitor`, based on `2bcbfe4`. Continued the 25-file in-progress change. Local commits, in order, are `88ab277` (shared producers), `c68f868` (display identity, persistence and backup), `5b26b19` (dock and widgets), `07bd15d` (bar, island and overlay routing), `17e4d36` (Studio and detailed editors), `8596039` (cancel disconnected slider grabs) and `c2583e2` (isolated integration coverage).

### Runtime behavior

- [Layout Studio](docs/MONITOR-PLACEMENT.md) shows all connected displays in compositor coordinates. The Settings window and the display being edited have separate identities. Select a display, copy an entire layout, or drag individual parts. Cross-display transfers and their undo/redo cover both ends. Invalid drops and interrupted gestures discard the preview.
- Each connected output has its own bar, dock, optional detached island, clock, statistics and extension layers. Media, Cava, network, weather, the countdown and activity tracking are shared. Input regions follow painted controls. The empty dock trigger is limited to the dock footprint. Passive desktop widgets and OSD let clicks through.
- A click pins the actual output before a popup maps or a page loads. System Monitor preserves the source through lazy construction and native remapping. Layout Studio starts with the invoking display selected. Keyboard commands and notifications follow focus unless a display is selected. Async network, Bluetooth and keyboard layout feedback keeps the action origin.
- `monitor-layouts.json` version 1 sits beside the existing settings. Shared files and legacy connector choices remain defaults. Unique model/serial pairs survive cable changes. Missing or duplicate serials use connector IDs. When no instance of an enabled part remains on a connected screen, one temporary copy can appear on the first screen. Unplug, return, scale and rotation alone do not write profiles. Invalid layout files are protected from writes. Full settings backups and named profiles include layouts. Theme-only exports omit them.

### Verification for this change

Ran only new checks. The ten cases in `tests/test_multimonitor_ipc.py` passed individually across the development runs. The real Quickshell entry point ran on private headless Sway outputs with software rendering, a temporary HOME, private Wayland and D-Bus sockets, synthetic compositor events and stubbed external commands. The first display was 1400 × 900 at 100%. The second was rotated 90° at negative coordinates and measured 720 × 1280 at 150%, then 864 × 1536 at 125%.

- The first real pointer clicks on the second display opened System Monitor and Layout Studio there while the compositor fixture kept keyboard focus on the first. Captured both outputs. Also checked retargeting already open windows, switching inspectors independently of the Settings window, bar style, local pins, widget and dock sliders, grid, launcher, calendar and delayed OSD.
- Checked empty regions, passive widget click-through, local desktop editing, map drag/drop, gap cancellation, destination snapping and undo/redo. Unplugging during a slider grab released it without changing the surviving display. Disabled and re-enabled an output, restarted the shell, simulated swapped connectors, checked on-disk bytes and exercised damaged-file recovery.
- Two visible bars shared one instrumented Cava process. Hiding one kept it running, hiding the last stopped it. Inline and detached islands shared one timer. View counts followed screen removal and return.
- Three cases in `tests/test_monitor_profiles.py` and the new `WidgetGridMath.test_per_output_panel_insets_and_fit` passed. These include the Hyprland snapshot adapter, identifier collisions, schema filtering, JS/Python import parity, backup, profile restore and reset. The pre-existing suites were not repeated.

### Installer 2.1 and boundaries

Compared with upstream master `e4affb2` without integrating it. Its maintenance helper preserved a temporary `monitor-layouts.json` byte for byte and kept runtime data out of the installed release manifest. Installer sources were left untouched. This entry is appended so the Installer 2.1 handoff at the start of the file can be retained. No merge, publication, deployment, live shell, compositor configuration or wallpaper changes.

Physical cable hotplug, real EDID reporting and native Niri/Hyprland sessions remain unverified. The private compositor does not reproduce hardware GPU effects, Bluetooth devices or a live PipeWire session. Cava lifecycle coverage used a synthetic level source.
