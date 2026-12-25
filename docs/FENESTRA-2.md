# Fenestra 2.0

The original Fenestra 2.0 preview was based on `codex/fenestra-next` at `d181c55`. The [current roadmap status](ROADMAP-STATUS.md) records the integrated work, verification, and explicit boundaries. The [existing studios and overview](FENESTRA-NEXT.md) are included. Keep your compositor and wallpaper setup. See [Niri and Hyprland setup](COMPOSITORS.md) for the current desktop backends. Live background refraction still depends on the [optional Niri integration](CONFIGURATION.md#optional-control-center-refraction).

## Update and rollback

The Fenestra updates page has separate Check, Update and Roll back actions. A confirmed update of a copied default config downloads the reviewed master commit, checks the local code, stages it, preserves current settings and restarts Quickshell. It tests the new shell through IPC and restores the previous copy if startup fails. This does not update the compositor or system packages. The UI disables self-update for linked/custom configs, unknown revisions or unsupported atomic exchange tools.

The version beside **Fenestra** names the exact release when its tag can be matched to the installed commit. A label such as `v0.3.0 · build` is the bundled base version, not an exact match; this is also the fallback when the tag cannot be checked offline. Only commit comparison can mark an update as available, never the version label.

**One-time recovery for early post-v0.2.0 copies.** Builds from `d066540` through `178154c` could treat the shipped `release-version.json` as a user setting, or omit it during a fresh copy. A stock copy may report a settings conflict or a modified code file and keep showing the same update. Do not delete the file or your profiles. Stop the installed Fenestra instance (finish any active capture first), run `./install.sh --update` from a clean, up-to-date checkout as described below, and restart Fenestra. This preserves settings and creates a recovery directory. The old updater cannot patch itself before staging; this terminal step is only needed for affected copies. Linked installations update in their source checkout with Git.

If a failed or interrupted update leaves the shell unavailable, use a separate checkout with `shell/tools/maintenance.py`. The recovery directory is recorded in `${XDG_STATE_HOME:-$HOME/.local/state}/fenestra/shell-update.json` (the `recovery.name` field), and displayed in the updates page. Stop only the Fenestra instance and use the recorded name in the rollback command below. Do not delete the recovery directory until the new shell works.


Use a separate checkout and stop the installed Quickshell instance through its usual launcher before exchanging files. Keep the old source checkout if the installation is a symlink. Verify that GNU mv supports both flags and that the destination filesystem supports rename exchange. Run as the desktop user.

```sh
git clone https://github.com/ukurnnn/fenestra.git ~/src/fenestra-2-preview
cd ~/src/fenestra-2-preview
mv --help | grep -E -- '--exchange|--no-copy'
python3 -B shell/tools/maintenance.py doctor
snapshot=$(python3 -B shell/tools/maintenance.py update) && printf '%s\n' "$snapshot"
```

`./install.sh --update` runs the same maintenance update for the default configuration path. Record the printed directory name before restarting Quickshell. The new installation is a copy at `$XDG_CONFIG_HOME/quickshell` (default `~/.config/quickshell`). It inherits local JSON settings, their repair backups, profiles and the last wallpaper path without broadening access to the config directory. Runtime symlinks are kept as links, including currently unavailable dotfile targets. If a link relies on a local file that would only survive in the old copy, move the target to a separate dotfiles directory and relink it before updating. The original directory or link moves into the adjacent recovery directory. Local QML modifications remain there. A successful terminal update or rollback resets the previous in-shell operation status; a known, independent old copy remains available for rollback. If another updater holds the lock, the terminal command refuses instead of waiting to install a potentially older checkout. A failed stage may leave an unused recovery directory. For a fresh install use the README installer.

To undo the exchange, stop Quickshell again. In the same terminal run the following command, or substitute the recorded directory name for `$snapshot`, then restart Quickshell. Changes since the update remain in the exchanged directory. This does not rewind external state such as cliphist.

```sh
python3 -B shell/tools/maintenance.py rollback "$snapshot"
```

`doctor` checks command availability and parses installed JSON. Missing optional tools disable their respective features. `python3 -B shell/tools/maintenance.py safe` starts a temporary Classic configuration with software rendering. Use a separate Wayland session and D-Bus for isolation. The process can still access desktop services.

## Material UI motion

Select Material UI in Theme Studio or run `qs ipc call style set material`. With interface animations enabled, the launcher rises without resizing its content. Settings pages fade through over 300 ms, with 75 ms for the outgoing page. Quick tiles soften on release and the switch thumb stretches during a press. The press wave uses Qt Quick Controls' optional `QtQuick.Controls.Material.impl` module, loaded on demand. This is a private Qt API. Check the ripple after Qt upgrades.

Switching to Classic or Glass keeps their existing movement. Turning off interface animations also releases Material wave instances. The motion regression test covers interrupted navigation, theme isolation and reduced motion.

## Everyday use

- Use **Tools → Automation** for [temporary shell scenarios](AUTOMATION.md). In **Extensions**, review permissions before enabling [declarative widgets](EXTENSIONS.md) and launcher aliases. Both features are opt-in.

- Choose Dynamic Island in the bar settings. Start a 1–86400 second timer with `qs ipc call timer start 300`. Click to pause or resume. IPC also provides `pause`, `resume`, `remaining`, `status` and `cancel`. The timer lives in the running shell.
- Mute an application in notification history to suppress its popups, including urgent ones. The reported application name is the key. History stays available in memory. Configure reversible DND/private-banner rules on Notifications → Focus rules.
- Set one or more environment variables before launching Quickshell for automatic DND. Matching any condition activates DND until all matches end. The manual setting survives and the urgent bypass follows the existing DND policy. An example is `FENESTRA_FOCUS_APP=org.example.Meeting qs`. Match an open app ID, focused workspace name, attached output name, connected Bluetooth MAC or current power profile with `FENESTRA_FOCUS_APP`, `FENESTRA_FOCUS_WORKSPACE`, `FENESTRA_FOCUS_MONITOR`, `FENESTRA_FOCUS_BLUETOOTH` or `FENESTRA_FOCUS_POWER`. Changes depend on service refreshes.
- Configure cliphist collection for text and images. Search with `@words` in the launcher. Pin a specific clipboard record. Image entries can be previewed on request. The optional filtered collector provides best-effort secret filtering before storage; other watchers and previously stored content are unaffected. See [launcher and clipboard](LAUNCHER-CLIPBOARD.md).
- Default cleanup keeps 50 recent unpinned entries plus pins. Set `FENESTRA_CLIPBOARD_DAYS=7` (1–999) to replace this option with age-based cleanup. Opening history records first observation by cliphist ID in private state. Confirm to delete eligible entries. If replacing the cliphist database externally, clear `$XDG_STATE_HOME/quickshell/clipboard-seen.json` (default state root `~/.local/state`) to prevent ID reuse. Clear all also removes pins.
- Theme Studio previews a draft. Layout Studio applies changes immediately. Use [Profiles & sessions](PROFILES-SESSIONS.md) to save settings and review window placement before confirming restoration. Presets update selected keys and print a recovery profile. Import and reset keep previous files under `.before-import-*` and replace each file atomically.

```sh
python3 -B shell/tools/profile.py save everyday
python3 -B shell/tools/profile.py preset work  # also gaming, night, battery
python3 -B shell/tools/profile.py list
python3 -B shell/tools/profile.py apply everyday
```

## Workspace placement

Run these commands from the running Niri or Hyprland desktop. Save requires a new file. Inspect the move list before restoring: session files are tied to the compositor type and ambiguous windows are not moved. Old Niri files remain usable on Niri, not on Hyprland. The restore moves only existing windows, never launches apps. If interrupted, run the plan again. See [Profiles and sessions](PROFILES-SESSIONS.md) for exact matching and rollback rules.

```sh
python3 -B shell/tools/session.py save ~/fenestra-session.json
python3 -B shell/tools/session.py plan ~/fenestra-session.json
python3 -B shell/tools/session.py restore ~/fenestra-session.json
```

## Audit and priorities

| Priority | Observed behavior and changes | Acceptance for the next milestone |
| --- | --- | --- |
| P0 | Moving modules forward could hide them. The right group preview disagreed with the rendered order. Layout Studio now preserves visibility and mirrors the bar. | Exercise all directions, hidden states and mixed DPI with two outputs. |
| P0 | Per-file settings writes and installation replacement need recovery. Added recovery copies, error rollback, a lock for updates and a separate diagnostic launch. | Repeat interrupted upgrades on several filesystems and verify restoration from a relative symlink. |
| P1 | Overview used to stay instantiated. The loader now releases it after 15 seconds. Hidden network polling stops. Some overlays follow the active output via NiriService. | Profile repeated opening, hotplug and cold starts on physical displays. Track retained QML objects and GPU allocations. |
| P1 | Shared focus and disabled feedback were inconsistent. Material switches morph, Classic uses simpler shapes and Glass retains its shader pipeline. | Compare keyboard focus, readable labels and contrast at fractional scales. Benchmark background sampling separately from shader highlights. |
| P1 | Settings and its audio page already handle PipeWire devices and streams. Capture, recording, media and launcher search already exist. | Verify actual device changes, recording preview, copy/save and per-stream volume with real services. Check launcher ranking and image thumbnails. |
| P2 | Widgets support placement and Studio integration. Profiles cover combined presets. Focus rules currently control DND only. | Add independent Studio import/export, widget sizing constraints and reversible additional automation actions with migration tests. |
| P2 | Third-party QML can execute code in the host process. | Design a versioned out-of-process extension API with explicit capabilities, crash isolation and disable/recovery tests before loading untrusted modules. |

## Validation

Run `python3 -B -m unittest discover -s tests -v`. See [render validation](RENDER-VALIDATION.md) for graphics prerequisites. Enable `FENESTRA_TEST_GLASS=1 FENESTRA_TEST_IPC=1 FENESTRA_TEST_QSB=1 FENESTRA_TEST_LAUNCHER_KEYS=1` only in a disposable session.

A nested Niri-glass session on headless Sway ran 60 tests in 45 seconds. Three additional control tests passed with software rendering. The real placement exercise saved two Kitty windows and moved one back, leaving zero pending moves. Physical Bluetooth, audio routing and portal integration remain unverified. The session had no PipeWire server and some desktop portals failed to start. CI-style qmllint over 93 QML files reported 19 PanelWindow creation warnings and two margins warnings, with no syntax errors.

One run per theme and scale of `tests/run_center_matrix.py --isolated-wayland --repeats 1` recorded the following p95 frame intervals in milliseconds. The early run overlapped development. The later run followed the UI work. All six idle samples had zero frame swaps. These are Qt frame signals from the fixture, with insufficient repetitions to infer a speedup.

| Style | 1× early → later | 1.5× early → later |
| --- | --- | --- |
| Glass | 18 → 18 | 20 → 19 |
| Material UI | 7 → 7 | 7 → 7 |
| Classic | 7 → 7 | 7 → 7 |

A separate single-process sample compared clean archives in nested Niri with default settings. RSS in MiB came from Linux smaps_rollup. Each cycle used IPC to show and hide Workspace Overview with 250 ms between calls. Idle CPU used process ticks over five seconds at 100 ticks per second, expressed as a fraction of one logical CPU.

| Revision | Idle RSS | After 10 cycles | After 20 cycles | 16 s later | Idle CPU |
| --- | --- | --- | --- | --- | --- |
| d181c55 | 352.1 | 362.1 | 360.5 | 356.9 | 3.8% |
| bcbbd17 | 355.8 | 370.9 | 369.7 | 365.1 | 4.0% |

RSS fell slightly between the two batches in both runs. Final RSS increased by 8.1 MiB relative to the baseline. This short run cannot exclude leaks or establish an improvement.
