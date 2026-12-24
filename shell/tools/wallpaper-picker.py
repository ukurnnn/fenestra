#!/usr/bin/env python3
"""Read-only gallery/preview and explicit wallpaper actions for Fenestra.

The existing live-wallpaper Matugen watcher remains the single committer of
palette changes. Preview invokes its generator without writing a palette.
"""
import argparse
import configparser
from contextlib import contextmanager
import fcntl
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from types import SimpleNamespace

IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp", ".avif", ".tiff", ".tif", ".ppm", ".pgm", ".pbm"}
TRANSITIONS = ("none", "simple", "fade", "left", "right", "top", "bottom", "wipe", "wave", "grow", "center", "any", "outer", "random")
MAX_ITEMS = 10000
MAX_ENTRIES = 50000
MAX_DEPTH = 8
MAX_STATE = 2 * 1024 * 1024
OUTPUT = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\Z")


def load_matugen():
    script = Path(__file__).resolve().with_name("matugen-palette.py")
    spec = importlib.util.spec_from_file_location("fenestra_matugen_palette", script)
    if spec is None or spec.loader is None:
        raise RuntimeError("Matugen palette helper is unavailable")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def xdg_config():
    value = os.environ.get("XDG_CONFIG_HOME", "")
    return Path(value) if Path(value).is_absolute() else Path.home() / ".config"


def state_path():
    return xdg_config() / "fenestra/wallpaper-picker.json"


def read_state():
    path = state_path()
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        return {"version": 1, "directory": "", "favorites": []}
    with os.fdopen(fd, "rb") as source:
        info = os.fstat(source.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
            raise ValueError("Invalid wallpaper picker state file")
        raw = source.read(MAX_STATE + 1)
    if len(raw) > MAX_STATE:
        raise ValueError("Wallpaper picker state is too large")
    state = json.loads(raw)
    if (not isinstance(state, dict) or state.get("version") != 1
            or not isinstance(state.get("directory"), str)
            or (state["directory"] and not Path(state["directory"]).is_absolute())
            or not isinstance(state.get("favorites"), list)
            or not all(isinstance(item, str) and Path(item).is_absolute() for item in state["favorites"])):
        raise ValueError("Invalid wallpaper picker state")
    return state


@contextmanager
def state_lock():
    path = state_path().with_suffix(".lock")
    path.parent.mkdir(parents=True, exist_ok=True)
    fd = os.open(path, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
            raise ValueError("Invalid wallpaper picker state lock")
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield
    except BlockingIOError as exc:
        raise ValueError("Wallpaper picker state is busy; retry") from exc
    finally:
        os.close(fd)


def write_state(state):
    path = state_path()
    data = (json.dumps(state, ensure_ascii=True, indent=2) + "\n").encode("utf-8")
    if len(data) > MAX_STATE:
        raise ValueError("Wallpaper picker state is too large")
    # Call only under the lock. Refuse an unwritable/corrupt managed state.
    read_state()
    with tempfile.NamedTemporaryFile(dir=path.parent, prefix=".wallpaper-picker-", delete=False) as out:
        temporary = Path(out.name)
        try:
            out.write(data)
            out.flush()
            os.fsync(out.fileno())
        except BaseException:
            temporary.unlink(missing_ok=True)
            raise
    try:
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def home_expand(value):
    # Never evaluate shell expansions, commands, or arbitrary variables in
    # user-dirs.dirs / Waypaper settings. Only the documented HOME prefix.
    home = Path.home()
    if value in ("~", "$HOME", "${HOME}"):
        return home
    for prefix in ("~/", "$HOME/", "${HOME}/"):
        if value.startswith(prefix):
            return home / value[len(prefix):]
    return Path(value)


def default_directory():
    home = Path.home()
    pictures = home / "Pictures"
    try:
        with (xdg_config() / "user-dirs.dirs").open(encoding="utf-8") as source:
            match = re.search(r'^\s*XDG_PICTURES_DIR="([^"\n]+)"\s*$', source.read(16384), re.M)
        if match:
            candidate = home_expand(match[1])
            if candidate.is_absolute():
                pictures = candidate
    except (OSError, UnicodeError):
        pass
    candidates = [pictures / "Wallpapers", home / "Pictures/Wallpapers"]
    # Older installs may have a custom Waypaper folder. Use it only as a
    # read-only fallback for initial browsing, never alter Waypaper config.
    try:
        cfg = configparser.ConfigParser(interpolation=None, strict=False)
        with (xdg_config() / "waypaper/config.ini").open(encoding="utf-8-sig") as source:
            cfg.read_string(source.read(16384))
        settings = cfg["Settings"] if cfg.has_section("Settings") else cfg.defaults()
        folder = settings.get("folder", "").strip()
        if folder:
            wp = home_expand(folder)
            candidates.append(wp if wp.is_absolute() else home / wp)
    except (OSError, UnicodeError, configparser.Error):
        pass
    return next((p for p in candidates if p.is_dir()), candidates[0])


def directory_for(value, state, *, require_exists=False):
    if value is not None and not value.strip():
        raise ValueError("Wallpaper directory must not be empty")
    raw = value if value is not None else state["directory"]
    path = home_expand(raw) if raw else default_directory()
    if not path.is_absolute():
        raise ValueError("Wallpaper directory must be an absolute path")
    path = path.resolve()
    if (require_exists or value is not None) and not path.is_dir():
        raise ValueError(f"Wallpaper directory does not exist: {path}")
    return path


def validate_image(value, directory):
    raw = Path(value)
    if not raw.is_absolute() or raw.suffix.lower() not in IMAGE_SUFFIXES:
        raise ValueError("Choose a supported local wallpaper image")
    path = raw.resolve(strict=True)
    # Refuse escaped paths and nonregular devices/FIFOs. Internal symlink
    # aliases are not gallery entries; use the canonical image itself.
    if path == directory or not path.is_relative_to(directory) or path != raw:
        raise ValueError("Wallpaper must be a regular image inside the chosen directory")
    if not path.is_file() or path.suffix.lower() not in IMAGE_SUFFIXES:
        raise ValueError("Wallpaper is not a supported regular image")
    return path


def scan_images(directory):
    if not directory.is_dir():
        return [], False
    items = []
    pending = [(directory, 0)]
    visited = 0
    truncated = False
    omitted_depth = False
    while pending:
        path, depth = pending.pop()
        try:
            with os.scandir(path) as iterator:
                entries = []
                for entry in iterator:
                    visited += 1
                    if visited > MAX_ENTRIES:
                        truncated = True
                        break
                    if not entry.name.startswith("."):
                        entries.append(entry)
        except OSError:
            # Report an unreadable root; unreadable subfolders need not hide
            # the rest of the user's collection.
            if path == directory:
                raise
            continue
        for entry in sorted(entries, key=lambda e: (e.name.casefold(), e.name)):
            try:
                if entry.is_dir(follow_symlinks=False):
                    if depth < MAX_DEPTH:
                        pending.append((Path(entry.path), depth + 1))
                    else:
                        omitted_depth = True
                elif entry.is_file(follow_symlinks=False) and Path(entry.name).suffix.lower() in IMAGE_SUFFIXES:
                    items.append(Path(entry.path))
                    if len(items) >= MAX_ITEMS:
                        truncated = True
                        break
            except OSError:
                continue
        if truncated:
            break
    return sorted(items, key=lambda p: (str(p.relative_to(directory)).casefold(), str(p))), truncated or omitted_depth


def query_backend(output, mat):
    """Use only live daemon answers and its default namespace. Never mark a
    wallpaper current using stale Waypaper/state, and avoid targeting unseen
    namespace variants or outputs.
    """
    for backend in ("awww", "swww"):
        executable = shutil.which(backend)
        if not executable:
            continue
        variants = (["query", "--json"], ["query"]) if backend == "awww" else (["query"],)
        for flags in variants:
            try:
                proc = subprocess.run([executable, *flags], stdin=subprocess.DEVNULL, capture_output=True,
                                      text=True, timeout=2, check=False)
                rows = mat.parse_wallpaper_query(proc.stdout) if proc.returncode == 0 else []
            except (OSError, UnicodeError, subprocess.SubprocessError):
                continue
            if not rows:
                continue
            if not output or any(row[0] == output for row in rows):
                return backend, executable, rows
            break
    return "", None, []


def current_path(rows, output):
    selected = [row for row in rows if not output or row[0] == output]
    unique = {(kind, str(value)) for _, kind, value in selected}
    if len(unique) != 1:
        return ""
    kind, value = next(iter(unique))
    if kind != "image" or not Path(value).is_absolute():
        return ""
    try:
        path = Path(value).resolve(strict=True)
        return str(path) if path.is_file() else ""
    except (OSError, RuntimeError, ValueError):
        return ""


def snapshot(directory, state, output, mat):
    backend, _, rows = query_backend(output, mat)
    current = current_path(rows, output)
    images, truncated = scan_images(directory)
    favorites = set(state["favorites"])
    return {"items": [{"path": str(path), "uri": path.as_uri(), "name": path.name,
                        "favorite": str(path) in favorites, "current": str(path) == current}
                       for path in images],
            "directory": str(directory), "current": current, "backend": backend,
            "outputs": sorted({row[0] for row in rows}), "directoryMissing": not directory.is_dir(),
            "truncated": truncated}


def apply_image(path, output, transition, mat):
    backend, executable, rows = query_backend(output, mat)
    if executable is None:
        raise ValueError("No responsive awww/swww wallpaper daemon for this output")
    if output and not any(row[0] == output for row in rows):
        raise ValueError("Selected wallpaper output is unavailable")
    command = [executable, "img", "--transition-type", transition]
    if transition != "none":
        command.extend(("--transition-duration", "0.9", "--transition-fps", "60"))
    if output:
        command.extend(("--outputs", output))
    # Absolute paths prevent option injection; explicit `--` prevents a future
    # backend from interpreting a filename as a flag or shell fragment.
    command.extend(("--", str(path)))
    proc = subprocess.run(command, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=40)
    if proc.returncode:
        detail = proc.stderr.strip()[:500]
        raise ValueError(f"{backend} could not apply the wallpaper" + (f": {detail}" if detail else ""))
    _, _, rows = query_backend(output, mat)
    return {"ok": True, "path": str(path), "current": current_path(rows, output), "backend": backend}


def preview_image(path, mode, mat):
    defaults_path = Path(__file__).resolve().parents[1] / "matugen-colors.default.json"
    defaults = json.loads(defaults_path.read_text(encoding="utf-8"))
    palette, _ = mat.generate(SimpleNamespace(wallpaper=True, scheme=None, mode=mode), defaults, wallpaper=path)
    return {"palette": palette, "path": str(path), "mode": mode}


class JsonArgumentParser(argparse.ArgumentParser):
    def error(self, message):
        print(json.dumps({"ok": False, "error": message}, ensure_ascii=True))
        self.exit(2)


def parse_args():
    parser = JsonArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("list", "directory", "favorite", "apply", "preview"))
    parser.add_argument("--directory")
    parser.add_argument("--path")
    parser.add_argument("--output", default="")
    parser.add_argument("--transition", choices=TRANSITIONS, default="fade")
    parser.add_argument("--mode", choices=("light", "dark"), default="dark")
    args = parser.parse_args()
    if args.output and not OUTPUT.fullmatch(args.output):
        parser.error("invalid output name")
    if args.action == "directory" and not args.directory:
        parser.error("directory requires --directory")
    if args.action in ("favorite", "apply", "preview") and not args.path:
        parser.error(f"{args.action} requires --path")
    return args


def main():
    args = parse_args()
    try:
        mat = load_matugen()
        if args.action in ("directory", "favorite"):
            with state_lock():
                state = read_state()
                directory = directory_for(args.directory, state, require_exists=True)
                if args.action == "directory":
                    state["directory"] = str(directory)
                else:
                    path = str(validate_image(args.path, directory))
                    favorites = set(state["favorites"])
                    favorites.symmetric_difference_update({path})
                    state["favorites"] = sorted(favorites)
                write_state(state)
            result = snapshot(directory, state, args.output, mat)
        else:
            state = read_state()
            directory = directory_for(args.directory, state, require_exists=args.action != "list")
            if args.action == "list":
                result = snapshot(directory, state, args.output, mat)
            else:
                path = validate_image(args.path, directory)
                if args.action == "apply":
                    result = apply_image(path, args.output, args.transition, mat)
                else:
                    result = preview_image(path, args.mode, mat)
        print(json.dumps(result, ensure_ascii=True))
        return 0
    except (OSError, ValueError, TypeError, KeyError, RuntimeError, subprocess.SubprocessError) as exc:
        print(json.dumps({"ok": False, "error": str(exc)[:1000]}, ensure_ascii=True))
        return 2


if __name__ == "__main__":
    sys.exit(main())
