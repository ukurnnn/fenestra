# Verifying a Fenestra polish build

This is a release check for the existing interface, not a feature or a performance benchmark.
Use an **empty, disposable layer-shell display**, private session D-Bus, temporary HOME and
XDG directories. Never point screen capture or the test shell at a normal desktop.
The tests also reject the normal login's runtime directory and D-Bus address.

On the test display (1920×1080 at compositor scale 1 in our run), from the repository root:

```sh
FENESTRA_TEST_IPC=1 FENESTRA_TEST_POLISH_MATRIX=1 \
  FENESTRA_POLISH_FRAMES="$PWD/polish-frames" \
  python3 -B -m unittest discover -s tests -p test_polish_matrix_ipc.py -v
```

Requires Quickshell, `grim`, Matugen and Python with Pillow. Omit
`FENESTRA_POLISH_FRAMES` to validate without saving files. The 48 captures are the
**whole virtual output**, not widget crops: Glass / Classic / Material, dark / light,
top / bottom / left / right, 100% / 150% shell font scale. The fixture uses a plain
synthetic backdrop and the actual Colors and Bar pages. It measures the painted
attachment point, checks the other edges are clear, and compares real page pixels
after applying the palette and changing text size. It also checks the effective
configuration and the loaded page using temporary test-only instrumentation.

The ordinary unit suite does not enable this capture. CI-style headless Sway
checks are complementary: run the existing `test_*ipc.py` suite on its dedicated
display. These checks do **not** establish physical GPU/scanout performance,
hardware brightness behavior, or patched-compositor background refraction.
