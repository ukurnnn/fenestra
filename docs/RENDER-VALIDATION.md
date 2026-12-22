# Control Center render validation

This is an opt-in diagnostic for the three interface styles. It does not choose a
faster style or claim a desktop performance or power improvement.

## Run on a disposable Wayland session

Use a separate nested compositor window, temporary HOME and XDG directories and
a separate D-Bus session; never point the runner at the normal desktop. For
nested Niri, launch `niri -c /path/to/temporary/config.kdl` without `--session`.
Set `WAYLAND_DISPLAY` to the nested socket, `XDG_RUNTIME_DIR` to its temporary
runtime directory, and use that session for both commands:

```sh
python3 -B tests/run_center_matrix.py --isolated-wayland --repeats 3
FENESTRA_TEST_GLASS=1 QT_QPA_PLATFORM=wayland \
  python3 -B -m unittest discover -s tests -p test_controls.py -v
```

The runner opens the actual Control Center in a fresh Quickshell process on each
trial. It seeds a valid configuration and verifies the effective style and
interface scale, then looks at a two-second idle window after two seconds of warm
up and six Colors/Fonts page changes at 500 ms intervals. It prints every trial
plus medians. The QML fixture's original longer diagnostic remains the default
when launched without the matrix runner.

`frameSwapped` is a Qt frame-submission signal here, not a physical presentation
timestamp. A transition that does not produce at least two frame signals yields
no interval. The output prints `null` when no intervals are available; it is not
zero latency. Record the nested output size and refresh, Qt/Quickshell versions,
rendering backend, and whether the nested window was visible. For a meaningful
presentation benchmark, repeat on a dedicated output with compositor presentation
timestamps (or an external sensor), and keep refresh, scene, power profile and
workload fixed; do not compare this matrix to physical timings.

## Hardware-hosted nested baseline

Run on 2026-12-22 against `06a0cdf`, with three fresh processes
per combination. The real host ran Niri 26.04, Quickshell 0.3.2 and Qt 6.12.1;
the nested compositor reported a virtual 936 × 1000 / 60 Hz output. This was
an ordinary nested window, not direct scanout. Optional Niri-glass and forced
software rendering were both disabled. The sample vectors are in parentheses.

| Style | UI scale | Median idle frames | Median active frames | Median p95 |
|---|---:|---:|---:|---:|
| Glass | 100% | 1 (2/1/1) | 3 (3/3/3) | n/a |
| Glass | 150% | 0 (1/0/0) | 3 (3/3/3) | n/a |
| Material UI | 100% | 1 (1/1/1) | 3 (3/3/3) | n/a |
| Material UI | 150% | 1 (1/1/1) | 3 (3/3/3) | n/a |
| Classic | 100% | 1 (1/1/1) | 3 (3/3/3) | n/a |
| Classic | 150% | 1 (1/1/1) | 3 (3/3/3) | n/a |

Every active run produced too few within-transition intervals to estimate p95.
These numbers confirm the settings matrix and diagnostic run, not equivalent
rendering speed, presentation cadence, GPU cost, or efficiency.

All three tests in the contrast command passed in the same nested Niri run
(registry, missing temperature sensor, render contrast). The contrast fixture
renders actual Fenestra tile/search components at both
interface scales with three styles, three palettes, EN/RU and two opacity
levels. It samples 72 cards against light and dark backgrounds, using a 4.5:1
threshold for both text roles. It is not a full-shell screenshot comparison and
does not measure readability over a real refracted window.

## Adaptive Glass: keep compositor experimentation separate

The current `glassAdaptive` uses the shell palette as a brightness estimate; it
does **not** inspect windows or capture the user’s desktop. [Upstream Niri](https://niri-wm.github.io/niri/Window-Effects.html#non-xray-effects-experimental)
can blur what is underneath a panel with `xray false`, but describes that path
as more expensive and experimental. The documented controls do not expose
scene luminance to a Quickshell shader. The project's optional
[Niri-glass integration](CONFIGURATION.md#optional-control-center-refraction)
provides compositor refraction for one backing surface and should stay opt-in.
A read-only `niri validate` of the example on the host used above rejected the
`liquid-glass` node, so this executable cannot run that optional path.

A useful future comparison is a dedicated nested compositor with synthetic
light/dark panes behind one panel: keep tint and controls fixed, alternate
normal blur and the existing opt-in refraction, and record matched contrast
and presentation samples. Do not silently use a desktop-capture loop or treat
a wallpaper sample as a measurement of a live window. Without an explicit
compositor-supported source for the underlying scene, no change to default
Adaptive Glass is proposed.

## Whole-shell process and lifecycle measurements

See [the private offscreen Niri benchmark](PERFORMANCE.md) for a reproducible
wide/narrow matrix with process CPU, RSS/PSS, observed page readiness and a
separate cache-release check. Do not compare its software-rendered timings to
the older ordinary nested-window results above.
