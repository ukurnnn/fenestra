# A private, repeatable Fenestra performance check

Use this opt-in bench to compare two revisions on the **same Linux host**, without
opening a window on your normal desktop. It runs the complete shell and exercises
the same Control Center IPC as a shortcut. It is not a GPU benchmark, a battery
measurement, a physical hotplug or a claim that one theme is faster.

For the separate opt-in real-GPU test, see [AMD Polaris idle resources and panel opening latency](benchmarks/efficiency-polaris-2026-12-23.md).
For work specific to the media bar, see the [CAVA timer and Canvas comparison](benchmarks/cava-idle-2026-12-23.md).

## Reproduce

From the checkout on Arch Linux:

```bash
bash tests/performance/run.sh --smoke                 # one narrow Glass trial
bash tests/performance/run.sh --repeats 2 > matrix.jsonl
python3 -B tests/performance/report.py matrix.jsonl   # validates 24 trials
bash tests/performance/run.sh --lifecycle > lifecycle.jsonl
```

Requirements: a merged-`/usr` Arch layout with Bubblewrap/user namespaces,
Niri, Quickshell, Qt 6 (`qml6`, Qt Wayland Compositor + XdgShell, Qt Quick),
Mesa llvmpipe, Python 3, `dbus-daemon`, `gdbus`, Git and GNU timeout. The
runner does not install anything. If the private session cannot start, it
fails; do not point this tool at the login session. Each command is capped at
seven minutes; repeats are limited to 1–3. A truncated run is not a baseline.

The runner creates private network, PID and mount namespaces, a new D-Bus
session without activation services, an empty home and XDG directories, and an
offscreen Qt Wayland parent hosting a real nested Niri. The login Wayland, bus,
audio, clipboard, wallpaper manager, host `/home`, `/run`, `/sys` and GPU/input
devices are not mounted. Only the repository's `shell` and fixture, system
libraries/fonts and a few loader/font files are mounted read-only. Package and
device commands are stubbed; internal IPC, pages, styling and rendering are
real. Generated settings and logs vanish with the sandbox; only stdout/stderr
can leave it. Standard output contains JSON records, not desktop contents.
The booted kernel still supplies global CPU/memory counters through procfs.

## What a number means

- Two virtual outputs, in **separate** runs, with dimensions confirmed by Niri
  and Fenestra. UI font scale 100/150% is not compositor display scaling.
  A fresh Quickshell PID and configuration is used for every trial; the second
  repetition reverses the order of the six style/scale pairs.
- Both Colors and Fonts are opened once first. **Idle** means Colors stays open
  with no commands for two seconds (not an empty desktop). **Active** means
  six alternating Fonts/Colors requests, nominally 300 ms apart; a slow request
  gets to finish instead of being silently dropped. The actual intervals and
  six raw timings are retained. The whole shell is present in both phases.
- Process CPU is the change in `utime+stime` from `/proc/PID/stat`, divided by
  clock frequency and measured wall time. **100% = one logical CPU.** The
  one-tick resolution is 0.5 percentage point over two seconds at 100 Hz.
  Niri, the fixture, CLI children and other host processes are not included.
  End-of-phase RSS and PSS come from the same PID's `smaps_rollup` and are
  converted from KiB to MiB. They are snapshots, not peaks or allocated heap.
- **Route ready** starts before launching `qs ipc ... controlcenter open` and
  stops when a separate IPC read sees the target page visible, loaded and laid
  out with nonzero dimensions. This deliberately includes CLI and polling
  overhead; it is not render time or input-to-photon latency. A frame count
  is Qt's `frameSwapped` submissions from the Control Center window only,
  **not** screen refresh or presentation. No p95 FPS or frame deadline is
  inferred.
- The separate lifecycle command starts a new process with a harmless
  synthetic application in nested Niri. Eight real Control Center → Workspace
  Overview → closed cycles exercise both caches. It checks the number of
  retained Control Center pages and whether the Overview loader still owns an
  item before/after the normal 15-second release. It reports bar-only idle
  CPU/memory, first observed IPC readiness, and post-cycle process memory.
  This proves specific QML objects were released, not absence of heap leaks.

## Network-indicator polish: bounded work, not a whole-shell speedup

The visible network tile samples every three seconds. On the old bar, one
sample started a shell, two `nmcli` calls and five filters (two each of
`grep` and `head`, one `cut`). Even Ethernet/offline samples enumerated Wi-Fi
access points with automatic scanning. The revised bar executes only one
`nmcli device status` for wired/offline, or two direct commands for Wi-Fi
(the second reads cached signal for the chosen interface with `--rescan no`).
It doesn't change the sampling interval or the explicit scan in the popup.

The real-bar IPC regression uses deterministic device responses instead of
the host network. The baseline recorded both a device read and a Wi-Fi read
while offline, and a visible left bar stopped sampling altogether. The revised
bar recorded just the device read while offline/on Ethernet, two reads for
active Wi-Fi, and zero for one full three-second interval while hidden.
It displayed the new signal on the left rail without opening a popup. This
tests demand and command counts, not a physical network or battery drain.

Matched single runs (`--smoke` and `--lifecycle`, 936×1000, 100%, same
shared host, Quickshell 0.3.2/Niri 26.04, llvmpipe):

| Shell | Cold IPC (s) | Six warm route observations, median (ms) | After eviction: CPU (% of one core), RSS/PSS (MiB) |
|---|---:|---:|---|
| Before, `2cd946f` | 1.64 | 83.4 | 13.5%, 547.1 / 387.5 |
| After, `c4d5f25` | 1.62 | 88.5 | 13.0%, 547.2 / 383.3 |

Both runs released the Overview and two cached Control Center pages after eight
open/close cycles. [Raw records](benchmarks/polish-network-2026-12-22.json)
include both active and idle results. The bench stubs system commands and
doesn't count helper CPU; under varying concurrent load the small timing/memory
differences aren't attributable to this patch. The supported gain is avoiding
the unnecessary processes and automatic Wi-Fi scans, not faster rendering.

## Avoiding redundant compositor model publications

Niri sends snapshots and incremental events; a focus notification can repeat
an already-known focused window, and a workspace activation can repeat the
current state. Previously those paths replaced the model even when all fields
were identical. A changed background-window title also recreated the focused
window object. Both window and workspace signals feed the launcher and other
shell bindings.

The 0.4.1 stabilization compares incoming IPC JSON structurally, including
nested data, before publishing a model. Key ordering is not a state change.
Real title, focus, layout, workspace, urgency, removal and reconnection
updates retain their existing handling. The Hyprland watcher still reads the
same authoritative domains on events, but suppresses an identical normalized
snapshot; when only one domain changes, the QML adapter does not publish
unchanged domain arrays or the unchanged focused window. It does not add
idle polling or remove the stream's initial or reconnect snapshot.

`tests/test_hypr_compositor_ipc.py` now checks a fake socket event that reads
`j/devices` but produces no duplicate output, followed by a true layout
change. The offscreen service fixture observes actual QML change signals:
layout-only Hyprland events must not update windows/workspaces/focus, and
no-op Niri focus/snapshot/activation/urgency events must not update models.
Changed Niri background title, nested focused-window geometry, focus,
activation and urgency are separately asserted. This establishes eliminated
redundant publications, not a measured CPU/RAM or rendering speedup.

For a subsequent performance comparison, use exact clean pre-change and
post-change checkouts, starting with `affef56` (the pre-stabilization master).
Run the private `--smoke` and `--lifecycle` commands above **sequentially** on
one isolated host, with separate output files; reverse A/B order in a second
pair and retain every raw record. If the private namespaces cannot start in
CI, report that limitation rather than run on the login session. Compare
cold IPC readiness, six warm route observations, same-phase CPU/RSS/PSS and
whether the expected caches were released; do not infer presented FPS from
Qt submissions. For actual GPU timings, use the separate opt-in hardware
harness from the same host and renderer, with no concurrent compositor
benchmarks. Do not mix software and hardware samples or compare absolute
numbers from different GitHub-hosted runners.

## Final integration smoke

After integrating the monitor, automation and extension features, `--smoke` completed on
`be12daa` with six confirmed page transitions on 936×1000 at Glass/100%.
[Raw final smoke](benchmarks/final-smoke-2026-12-22.jsonl). This was still llvmpipe;
reported host load was approximately 6.96 / 7.18 / 5.71 across eight logical CPUs.
The smoke record is a functional repeatability check, not a 24-trial matrix or a
speed comparison against the baseline. The matrix report intentionally rejects smoke files.

## Recorded baseline

This is one shared Arch host, not a controlled performance lab. Numbers from
other machines, process counts and drivers are not comparable. Quickshell
renders its OpenGL path with **Mesa llvmpipe on the CPU**; the outer Qt parent
also renders in software. There is no physical GPU or scanout in this test.
Only the ordinary Niri path was enabled: no optional Niri-glass refraction, no claim
about a real wallpaper or a physical output. The software renderer's allocation
and CPU time are part of the Quickshell process and can be substantial.

**2026-12-22, shell `4f73b16`.** Intel Xeon E3-1230 V2, 8 logical CPUs;
Arch Linux, Niri 26.04, Quickshell 0.3.2, Qt 6.12.1. Both virtual outputs
reported 60 Hz. All 24 Quickshell logs confirmed llvmpipe (LLVM 23.1.7);
the matrix did not retain a compositor driver string. The 24 fresh processes
completed all 144 page changes. [Raw records](benchmarks/center-2026-12-22.jsonl).

**The host was busy with other tests.** After trial 16 its system load averages
(1/5/15 minutes) were 11.72 / 6.98 / 4.93, rising to 13.42 / 8.30 / 5.51
around completion. These are aggregate runnable/uninterruptible load, not CPU
percent. Use this as a functional baseline and a reproducible procedure, **not**
a clean comparison between styles. The no-input window starts 600 ms after
preloading both pages; animation tails and background activity may contribute.
No speedup, memory reduction or production optimization is inferred.

CPU/RSS/PSS/submission pairs below are medians over two fresh processes per
condition, in idle / active order. Route readiness is the median of the twelve
individual route observations in that row. The half-frame medians are summaries
of integral counts; they are not rates.

| Output | Style | UI scale | CPU % (idle / active) | RSS MiB | PSS MiB | Qt submissions | Route ready ms |
|---|---|---:|---:|---:|---:|---:|---:|
| 936×1000 | glass | 100% | 24.5 / 86.1 | 746.6 / 719.0 | 585.0 / 557.4 | 6.0 / 27.0 | 97.6 |
| 936×1000 | glass | 150% | 28.5 / 87.2 | 748.7 / 724.1 | 587.2 / 562.7 | 7.0 / 26.5 | 100.8 |
| 936×1000 | material | 100% | 16.0 / 51.0 | 756.1 / 721.7 | 585.3 / 553.6 | 2.5 / 28.0 | 207.9 |
| 936×1000 | material | 150% | 17.5 / 50.9 | 751.8 / 710.0 | 581.5 / 538.3 | 3.0 / 30.5 | 196.0 |
| 936×1000 | classic | 100% | 12.2 / 64.9 | 741.4 / 713.7 | 574.9 / 546.1 | 2.0 / 32.5 | 106.6 |
| 936×1000 | classic | 150% | 13.2 / 76.1 | 738.6 / 720.6 | 577.2 / 559.1 | 2.0 / 38.0 | 101.6 |
| 1920×1080 | glass | 100% | 40.0 / 56.4 | 812.7 / 786.1 | 629.7 / 609.3 | 8.0 / 13.5 | 113.6 |
| 1920×1080 | glass | 150% | 39.2 / 51.2 | 829.0 / 794.7 | 647.6 / 609.5 | 8.5 / 11.0 | 175.4 |
| 1920×1080 | material | 100% | 27.0 / 33.9 | 814.2 / 796.5 | 632.6 / 611.0 | 7.0 / 16.5 | 183.3 |
| 1920×1080 | material | 150% | 23.7 / 25.9 | 787.4 / 747.6 | 596.7 / 558.1 | 7.0 / 9.5 | 262.1 |
| 1920×1080 | classic | 100% | 18.7 / 36.6 | 824.8 / 779.2 | 633.8 / 587.4 | 4.5 / 13.0 | 226.5 |
| 1920×1080 | classic | 150% | 21.5 / 45.0 | 807.5 / 778.4 | 628.5 / 599.1 | 4.0 / 14.5 | 103.0 |

**Cache lifecycle, one independent run.** With Material UI at 100%, 936×1000 and
one synthetic client, a fresh process first answered IPC after 1.58 s (not
first paint). Immediately after eight opening/closing cycles, three Control
Center pages were retained and the closed Workspace Overview still had a live
item. At the observation 15.55 s later, one page remained and the overview
item was gone. Whole-process RSS/PSS was 602/449 MiB shortly after startup,
642/488 MiB immediately after the cycles, and 540/386 MiB after the release
and another two seconds without input. Both Niri and Quickshell confirmed
llvmpipe for this run. [Raw lifecycle record](benchmarks/lifecycle-2026-12-22.jsonl).

This is evidence that the specified objects were released, not a byte-accurate
attribution of the drop to those objects. It doesn't establish long-term memory
stability or justify changing a renderer based on this trial. For physical
presentation latency, GPU allocations or mixed-DPI/hotplug, use a separately
approved dedicated hardware session with known driver, fixed refresh, controlled
load and actual presentation/driver counters. Do not mount the login session
into this test to obtain those measurements.

## Liquid Glass: decorative shader motion regression

This opt-in test exercises the **production** `GlassSurface.qml` and packed
native shader in a private Xvfb window with Mesa software OpenGL. It does not
sample the desktop and is not a Niri-glass/Hyprland protocol or physical GPU
test. It creates a fresh home, configuration, X11 display and D-Bus session;
it cannot apply a theme to the normal desktop. The runner replaces any
inherited compositor endpoint with a synthetic one.

Install the normal Quickshell/QML runtime and Xvfb, xauth, Mesa OpenGL and
dbus-run-session on the **QA host**, not on the user's active desktop. On a
Debian trixie CI runner with Quickshell available from trixie-backports, the
extra packages are `xvfb xauth libgl1-mesa-dri dbus-daemon`. Run as an
unprivileged user with a writable temporary directory and permitted local Unix
sockets:

```bash
FENESTRA_TEST_GLASS_MOTION=1 python3 -B -m unittest discover -s tests -p test_glass_motion.py -v
```

The test emits raw observed opening durations and, for each roughly 0.9-second
quiet interval, the number of shader sweep property updates and Qt Quick frame
submissions (not presented frames). It verifies:

- A slower 0.5× sweep takes longer than the 2× sweep, allowing scheduling noise.
- While opening, the paint geometry stays aligned with the actual panel; after
  resizing, shader dimensions follow the panel and do not restart the sweep.
- Opening, hiding mid-sweep, reducing motion mid-sweep, reopening with reduced
  motion, and reopening with the master motion control off all settle. There
  are no sweep updates and at most two Qt submissions per quiet interval.
  The quiet window uses a sleeping test subprocess rather than a repeating
  Qt Quick Timer, so the measurement does not itself drive the animation clock.
- Switching to Material or Classic disables the native Glass shader.

The test is intentionally opt-in because it requires the real Qt shader
backend. Run the same command sequentially in unmodified and candidate
checkouts on the same renderer; retain stdout and failures. A fixed animation
duration or a continuing decorative sweep is a regression, but the measured
wall-clock animation durations are **not** opening latency or FPS. Real
desktop CPU, compositor GPU cost and refraction quality still require a
separate controlled actual-compositor validation. If the test sandbox prevents private X11 and D-Bus socket creation, report
that limitation and run on an isolated CI host instead of the login session.

The separate **Liquid Glass QA** GitHub workflow runs motion/shader verification
and the Sway software visual baseline in parallel with the existing checks. It
keeps the existing test/lint workflows and their time limits unchanged; its
logs and synthetic screenshots are uploaded as distinct build artifacts.

Native compositor checks are slower and opt-in. Applying the PR label
`liquid-glass-native-ci` (or running the workflow with `native_build`) builds
the exact pinned native Niri patch with Rust 1.90.0 in a disposable CI home,
checks the staged candidate's capability marker and validates its config. It
does not promote or enable the binary. This is build evidence
only. A second opt-in, `liquid-glass-optics-ci` (or `native_optics`), also
attempts the actual displacement checks on a separately nested software Niri
compositor. A failed initialization, renderer or optical assertion must remain
visible as a failed check; it is not replaced with the Sway result. The optical
job is not proof of hardware presentation latency or performance even if it
succeeds.
