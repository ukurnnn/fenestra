"""Small, argv-only backend for Fenestra-initiated captures. No history or polling service."""
import base64
import json
import os
import re
from pathlib import Path
import shutil
import struct
import subprocess as sp
import sys
import time

if __package__:
    from . import hypr_ipc
else:
    import hypr_ipc

PNG_HEAD = b"\x89PNG\r\n\x1a\n"
PNG_END = b"\0\0\0\0IEND\xaeB\x60\x82"


def identity(path):
    """Session-only file identity; do not act on a different file at the old name."""
    try:
        st = path.stat()
        return f"{st.st_dev}:{st.st_ino}:{st.st_size}:{st.st_mtime_ns}"
    except OSError:
        return None


def png_size(path):
    """Read the actual pixel dimensions; a thumbnail or Wayland geometry can be scaled."""
    try:
        with path.open("rb") as f:
            header = f.read(24)
            if len(header) != 24 or header[:8] != PNG_HEAD or header[8:16] != b"\0\0\0\rIHDR":
                return None
            size = struct.unpack(">II", header[16:24])
            f.seek(-len(PNG_END), 2)
            return size if all(size) and f.read() == PNG_END else None
    except OSError:
        return None


def complete_png(path):
    return png_size(path) is not None


def _output_name(value):
    return isinstance(value, str) and 0 < len(value) < 256 and value.isprintable()


def _focused_output(backend, fallback):
    if backend == "hyprland":
        names = [m.get("name") for m in hypr_ipc.query("monitors")
                 if isinstance(m, dict) and m.get("focused") is True and not m.get("disabled")]
        name = names[0] if len(names) == 1 else None
    elif backend == "niri":
        output = sp.run(["niri", "msg", "-j", "focused-output"], capture_output=True, timeout=5)
        name = (json.loads(output.stdout or "null") or {}).get("name") if not output.returncode else None
    else:
        # Without compositor IPC, the UI only supplies a name for a single output.
        # Never let a focused-screen capture silently grow to the entire desktop.
        name = fallback
    return name if _output_name(name) else None


def capture(mode, path, fallback_output=None):
    backend = hypr_ipc.selected_backend()
    if mode == "area":
        # A shell launcher may have a live stdin pipe. slurp treats it as a
        # list of preset rectangles and waits for EOF before reading pointer input.
        selection = sp.run(["slurp", "-d"], stdin=sp.DEVNULL, capture_output=True)
        if selection.returncode or not selection.stdout.strip():
            # A user cancellation is not a failed save.
            reason = selection.stderr.strip().lower()
            return 2 if not reason or reason == b"selection cancelled" else 1
        # Only accept the rectangle syntax emitted by slurp. Abort on a broken
        # selector result; it must never be treated as an unscoped capture.
        geometry = selection.stdout.strip()
        if not re.fullmatch(rb"-?\d+,-?\d+ [1-9]\d*x[1-9]\d*", geometry):
            return 1
        argv = ["grim", "-g", os.fsdecode(geometry), str(path)]
    elif backend == "niri":
        argv = ["niri", "msg", "action", "screenshot-" + mode, "--write-to-disk", "true",
                "--show-pointer", "false", "--path", str(path)]
    elif mode == "screen":
        name = _focused_output(backend, fallback_output)
        if not name:
            return 6
        argv = ["grim", "-o", name, str(path)]
    elif backend == "hyprland":
        # -T uses the compositor's toplevel capture protocol. Cropping a rectangle
        # would also capture popups or private windows in front of this one.
        client = hypr_ipc.query("activewindow")
        stable_id = client.get("stableId") if isinstance(client, dict) else None
        if not (isinstance(stable_id, str) and 0 < len(stable_id) <= 256 and stable_id.isprintable()
                and client.get("mapped") is True):
            return 6
        argv = ["grim", "-T", stable_id, str(path)]
    else:
        return 6
    if sp.run(argv, timeout=15).returncode:
        return 1
    # Niri replies before the PNG writer finishes; nonempty is not complete.
    deadline = time.monotonic() + 5
    while not (size := png_size(path)):
        if time.monotonic() >= deadline:
            return 1
        time.sleep(0.04)
    print(json.dumps({"width": size[0], "height": size[1], "identity": identity(path)}))
    return 0


def record(path, fallback_output=None):
    recorder = shutil.which("wf-recorder") or shutil.which("wl-screenrec")
    if not recorder:
        return 127
    args = [recorder, "-f", str(path)]
    # Resolve a single output before starting, never an interactive prompt.
    name = _focused_output(hypr_ipc.selected_backend(), fallback_output)
    if not name:
        return 6
    args += ["--output", name]
    os.execv(recorder, args)  # SIGINT from the Stop button reaches the recorder itself.


def _boxes(file, start, end):
    """Bounded ISO base media boxes, yielding payload spans without reading frames."""
    offset = start
    while offset < end:
        file.seek(offset)
        header = file.read(8)
        if len(header) != 8:
            raise ValueError("short box")
        length, kind = struct.unpack(">I4s", header)
        header_size = 8
        if length == 1:
            extended = file.read(8)
            if len(extended) != 8:
                raise ValueError("short extended box")
            length, header_size = struct.unpack(">Q", extended)[0], 16
        elif length == 0:
            length = end - offset
        if length < header_size or length > end - offset:
            raise ValueError("invalid box size")
        yield kind, offset + header_size, offset + length
        offset += length


def finalized_mp4(path):
    # Both recorders write MP4. Even without ffprobe, require a real video
    # handler inside a finalized track and nonempty media, not just a filename.
    ftyp = media = video = False
    try:
        with path.open("rb") as f:
            for kind, a, b in _boxes(f, 0, path.stat().st_size):
                if kind == b"ftyp" and b - a >= 8:
                    ftyp = True
                elif kind == b"mdat" and b > a:
                    media = True
                elif kind == b"moov":
                    tracks = ((x, y) for key, x, y in _boxes(f, a, b) if key == b"trak")
                    for start, end in tracks:
                        for key, p, q in _boxes(f, start, end):
                            if key == b"mdia":
                                for child, i, j in _boxes(f, p, q):
                                    if child == b"hdlr" and j - i >= 12:
                                        f.seek(i + 8)
                                        video |= f.read(4) == b"vide"
    except (OSError, ValueError):
        return False
    return ftyp and media and video


def review(path):
    if not path.is_file() or not finalized_mp4(path):
        return 1
    if shutil.which("ffprobe"):
        probe = sp.run(["ffprobe", "-v", "error", "-protocol_whitelist", "file,pipe",
                        "-select_streams", "v:0", "-show_entries", "stream=width,height",
                        "-of", "json", str(path)], capture_output=True, timeout=15)
        streams = json.loads(probe.stdout or "{}").get("streams", [])
        if probe.returncode or not streams or not all(streams[0].get(k, 0) > 0 for k in ("width", "height")):
            return 1
    preview = ""
    if shutil.which("ffmpeg"):
        try:
            frame = sp.run(["ffmpeg", "-v", "error", "-nostdin", "-protocol_whitelist", "file,pipe",
                            "-i", str(path), "-map", "0:v:0", "-an", "-frames:v", "1",
                            "-vf", "scale=480:270:force_original_aspect_ratio=decrease",
                            "-c:v", "mjpeg", "-threads", "1", "-f", "image2pipe", "pipe:1"],
                           capture_output=True, timeout=8)
            if not frame.returncode and frame.stdout.startswith(b"\xff\xd8") and len(frame.stdout) <= 256 * 1024:
                preview = "data:image/jpeg;base64," + base64.b64encode(frame.stdout).decode("ascii")
        except (OSError, sp.TimeoutExpired):
            pass  # A thumbnail is optional; the validated recording is still available.
    print(json.dumps({"preview": preview, "identity": identity(path)}))
    return 0


def available_result(kind, path):
    return path.is_file() and (complete_png(path) if kind == "image" else finalized_mp4(path))


def open_result(kind, path):
    if not available_result(kind, path):
        return 3
    # xdg-open can stay attached to the viewer until the user closes it.
    # Reap the short-lived helper separately; do not block additional captures.
    viewer = sp.Popen(["xdg-open", str(path)], stdin=sp.DEVNULL, stdout=sp.DEVNULL,
                      stderr=sp.DEVNULL, start_new_session=True)
    try:
        return 0 if viewer.wait(timeout=0.4) == 0 else 1
    except sp.TimeoutExpired:
        return 0  # The viewer was launched; it need not close before returning.


def copy_result(kind, path):
    if not available_result(kind, path):
        return 3
    if kind == "image":
        with path.open("rb") as f:
            result = sp.run(["wl-copy", "--type", "image/png"], stdin=f,
                            stdout=sp.DEVNULL, stderr=sp.DEVNULL, timeout=8)
    elif kind == "video":
        result = sp.run(["wl-copy", "--type", "text/uri-list"], input=(path.as_uri() + "\r\n").encode(),
                        stdout=sp.DEVNULL, stderr=sp.DEVNULL, timeout=8)
    else:
        return 1
    return 0 if result.returncode == 0 else 1


def main(args):
    if len(args) not in (2, 3):
        return 64
    action, raw_path = args[:2]
    fallback = args[2] if len(args) == 3 else None
    path = Path(raw_path)
    if not path.is_absolute():
        return 64
    if fallback is not None:
        if action in ("screen", "record"):
            if not _output_name(fallback):
                return 64
        elif action in ("check-image", "check-video", "open-image", "open-video", "copy-image", "copy-video"):
            if not re.fullmatch(r"[0-9]+:[0-9]+:[0-9]+:-?[0-9]+", fallback):
                return 64
            if identity(path) != fallback:
                return 3
        else:
            return 64
    if action in ("screen", "area", "window", "record"):
        path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        if os.path.lexists(path):
            return 1  # Do not overwrite an existing capture or follow a destination link.
        return record(path, fallback) if action == "record" else capture(action, path, fallback)
    if action == "review-video":
        return review(path)
    if action in ("check-image", "check-video"):
        return 0 if available_result(action[6:], path) else 3
    if action in ("open-image", "open-video"):
        return open_result(action[5:], path)
    if action in ("copy-image", "copy-video"):
        return copy_result(action[5:], path)
    return 64


if __name__ == "__main__":
    os.umask(0o077)
    try:
        sys.exit(main(sys.argv[1:]))
    except FileNotFoundError:
        sys.exit(127)
    except (OSError, ValueError, RuntimeError, sp.TimeoutExpired):
        sys.exit(1)
