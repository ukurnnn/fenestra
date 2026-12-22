# Capture and audio

## Capture

**Control Center → Capture** (Захват) takes a screenshot of the focused screen,
focused window or a selected region. The controls hide before capture; opening
this page never starts a capture. With Niri, the screen/window modes use its
native screenshot actions. On Hyprland, **Screen** uses `grim -o` for the
focused output. **Window** uses the focused client's foreign-toplevel ID
(`grim -T`); this requires both a recent grim and compositor support. If that
ID or protocol is unavailable, the capture fails: it never takes the whole
screen or a rectangle that could contain someone else's window. **Region**
uses `slurp` + `grim` on either compositor. On other Wayland compositors,
**Window** is unavailable; **Screen** is available only if Quickshell reports
one named output and grim supports its capture protocol.

The last successful capture **in this shell session** stays on the page with
its filename, dimensions, preview, **Open** and **Copy**. A canceled region
selection (Esc), unavailable capture mode, or failed capture never replaces
that result. If the file is removed, the previous preview and actions no
longer pretend the file exists. PNGs are also copied automatically when
available. Copying a video puts a local file URI on the clipboard, not the
entire video in memory; paste it in a file manager. Clipboard buttons require
`wl-copy`. The file is already saved independently of clipboard success. Use
**Folders…** to change the locations in General. Capture keeps no persistent
history or thumbnail cache.

Recording is silent and uses `wf-recorder` or `wl-screenrec`. On Niri and Hyprland it
targets the focused output even with multiple monitors. It does not record when
the focused output cannot be identified; on an unsupported compositor a single
named output is the only fallback. Stop from the page or
the bar. Fenestra waits for the recorder and checks for a finished MP4 before
replacing the last result; a failed/empty or force-stopped recording is not
announced as a success or silently removed. If present, `ffprobe` also
validates a video track and `ffmpeg` adds a thumbnail from the first frame.
Without a thumbnail, **Open** still plays the file in the user's default app.
The existing screenshot hotkeys and IPC remain unchanged.

## Mixer

**Control Center → Sound** and the audio popup both use the same PipeWire node
classification and client control. Audio hardware/virtual devices are
distinguished from application streams by Quickshell's
[PwNode graph properties](https://quickshell.org/docs/v0.3.0/types/Quickshell.Services.Pipewire/PwNode/),
not by output names. Playback and recording clients are labeled separately;
mute and 0–150% levels operate on that stream alone. The thin mark is 100%.
The device selectors change the actual preferred WirePlumber node. What an
application does with an existing pinned route is up to the session manager.

## Safe checks

- `python3 -B -m unittest discover -s tests -p test_capture.py -v` checks the
  file/clipboard backends. Its optional playback sample uses synthesized color.
- In a **disposable Wayland session**:
  `FENESTRA_TEST_IPC=1 python3 -B -m unittest discover -s tests -p test_capture_audio_ipc.py -v`.
  It drives the actual controls with fixture pixels, never the desktop or
  microphone. With PipeWire/WirePlumber installed it starts a private
  null-only graph and a policy-only manager (no hardware discovery), and
  verifies separate playback/recording clients, mute, levels and selected
  devices. With FFmpeg it checks the video preview and failed-stop behavior.
