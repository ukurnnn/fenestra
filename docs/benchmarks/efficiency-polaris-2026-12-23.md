# v0.3.1 Efficiency: AMD Polaris measurements

**Shell under test:** v0.3.0 `621cacefef` vs. candidate `139609ef5e`.
[Raw samples and full revisions](efficiency-polaris-2026-12-23.jsonl). These are measurements of a
synthetic desktop, **not** of a user's live layout. Driver logs from Fenestra,
nested Niri and headless Sway all reported **AMD Radeon RX 590 GME (radeonsi,
Polaris10)**, not llvmpipe. Qt 6.12.1, Quickshell 0.3.2, Niri 26.04 (reported
as a modified build; optional Niri-glass disabled), Mesa 26.3.2.

## Measured

Material UI, 1280×720 at 60 Hz and 100% scale, one synthetic app/window.
The idle window lasted 75 s with overlays closed. CPU is percentage of **one**
logical core; memory figures are medians of 16 observations five seconds apart,
in MiB. CPU is the change in Linux process ticks over elapsed monotonic time.
The tree counts live QS descendants and their waited-child CPU, not the nested
compositors, synthetic app or IPC clients. PSS and RSS come from `smaps_rollup`.

| Idle | v0.3.0 | Candidate |
|---|---:|---:|
| QS CPU / process-tree CPU | 2.49% / 4.65% | 2.25% / 4.49% |
| QS RSS / proportional PSS | 313.4 / 205.9 | 306.6 / 197.0 |
| Tree RSS / proportional PSS | 329.3 / 210.8 | 322.1 / 201.9 |

Warm opens use the public IPC invoked by shortcuts. Timing includes launcher
command startup and stops at the first Qt `frameSwapped` with that overlay
visible and sized; the Colors page must also be loaded. Panels alternate
in a rotating order. Median / nearest-rank p95, in ms, **n=32 per panel/build**:

| Warm open | v0.3.0 | Candidate |
|---|---:|---:|
| Control Center → Colors | 136.7 / 173.8 | 103.0 / 149.2 |
| Launcher | 77.2 / 142.0 | 65.5 / 104.1 |
| Workspace Overview | 82.1 / 151.0 | 70.5 / 122.5 |

### First open after startup

The single first opens in the main runs are not quantiles. A separate, order-balanced
**ABBABAAB** check restarted the complete fixture for each run. Each fresh shell
settled for eight seconds; it then mapped each of the three panels once. This
short variant omits the 75 s idle and warm loops. Each process opens Colors,
Launcher, then Overview; it does not clear kernel or GPU caches. Median (min–max), in ms,
**n=4 per build**; no p95 is reported with so few samples.

| Fresh-process first open | v0.3.0 | Candidate |
|---|---:|---:|
| Control Center → Colors | 164.5 (161.5–171.5) | 173.1 (161.0–213.7) |
| Launcher | 67.3 (60.5–79.3) | 69.4 (57.4–89.7) |
| Workspace Overview | 129.9 (121.1–143.6) | 136.4 (127.3–148.6) |

The fresh-process medians were 2–9 ms higher on the candidate. All three
ranges overlapped; these four trials per build do not establish a cold-start
speedup or a consistent slowdown.

## How to interpret this

The candidate measured lower median and p95 for all three warm opens in this
pair. General idle memory and CPU stayed in the same range. The
machine was shared: idle-window one-minute load ranged from 3.0 to 5.9
for the baseline and 3.0 to 3.6 for the candidate (eight logical CPUs).
This is one full run per build, not a significance test. The idle run contains
no audio player, and the fixture window uses software rendering independently
of the verified hardware renderers in the shell and both compositors.
Do not extrapolate a product-wide speedup, battery estimate, physical input or
scanout latency, or animation-completion time. RSS can double-count shared pages;
PSS changes with other processes on the host. This no-player test does not
exercise stale media, audio visualizer frames, or brightness adjustments.
See the [CAVA frame-count comparison](cava-idle-2026-12-23.md) for a targeted workload.

## Reproduce

From the checkout containing the [hardware harness](../../tests/performance/hardware/launch.sh),
point it at each **clean** source checkout. Give every run a new empty directory.
Every successful run ends with a `done` record in `data.jsonl`; `idle` and
`latency` records summarize full runs. Aborted runs are not results.
This is opt-in and does not install dependencies.

```bash
mkdir /tmp/fenestra-polaris-A /tmp/fenestra-polaris-B
bash tests/performance/hardware/launch.sh /path/to/v0.3.0 /tmp/fenestra-polaris-A
bash tests/performance/hardware/launch.sh /path/to/candidate /tmp/fenestra-polaris-B
# For each fresh-process sequence run, repeat with a new directory and 'cold-only' as argument 3.
```

Requires a merged-/usr Linux layout, Bubblewrap user namespaces, an accessible
AMD `/dev/dri/renderD128`, Sway/swaymsg, Niri, Qt Wayland/Quickshell and
Python 3. If Sway is not installed system-wide, set `SWAY_ROOT` to an existing
trusted prefix containing `usr/bin/sway`, `usr/bin/swaymsg` and `usr/lib`.
The harness opens no window in the login session. It exposes a render node and
read-only sysfs, **not** a primary DRM card, physical inputs, network, real
D-Bus/Wayland socket or home directory. There is no software fallback.
