#!/usr/bin/env python3
"""Share bounded login data after separate administrator opt-ins."""
import argparse
from contextlib import contextmanager
import json
import os
from pathlib import Path
import re
import secrets
import stat
import sys

SHARED_ROOT = Path("/var/lib/fenestra-greeter-palette")
SHARED_DIR = "shared"
PALETTE = "matugen-colors.json"
LIMIT = 16 * 1024
HEX = re.compile(r"#[0-9a-fA-F]{6}\Z")
REQUIRED = ("bg", "surface", "surface1", "fg", "fgMuted", "accent", "red")
ROLES = (*REQUIRED, "overlay", "materialBorder", "materialOnPrimary")
DIR_FLAGS = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
READ_FLAGS = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK


def sanitize(value, complete=True):
    """Never pass through arbitrary strings, paths or additional data."""
    if not isinstance(value, dict):
        return None
    result = {key: value[key].lower() for key in ROLES
              if isinstance(value.get(key), str) and HEX.fullmatch(value[key])}
    if not result or (complete and not all(key in result for key in REQUIRED)):
        return None
    if "materialBorder" not in result and "overlay" in result:
        result["materialBorder"] = result["overlay"]
    return result


@contextmanager
def shared_directory(root=SHARED_ROOT, root_uid=0):
    """Only an administrator can choose which account owns the share.

    Hold directory descriptors throughout to avoid resolving untrusted symlinks.
    The chosen owner can replace regular palette data atomically, not the
    root-controlled directory entry or any other user's files.
    """
    root_fd = os.open(root, DIR_FLAGS)
    try:
        info = os.fstat(root_fd)
        if info.st_uid != root_uid or info.st_mode & 0o022:
            raise OSError("Untrusted palette root")
        directory_fd = os.open(SHARED_DIR, DIR_FLAGS, dir_fd=root_fd)
        try:
            info = os.fstat(directory_fd)
            if info.st_uid == root_uid or info.st_mode & 0o022:
                raise OSError("No selected palette publisher")
            yield directory_fd, info.st_uid
        finally:
            os.close(directory_fd)
    finally:
        os.close(root_fd)


def read_json(path, *, dir_fd=None, owner=None, complete=True, validator=None):
    try:
        fd = os.open(path, READ_FLAGS, dir_fd=dir_fd)
        with os.fdopen(fd, "rb") as stream:
            info = os.fstat(stream.fileno())
            if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_size > LIMIT:
                return None
            if owner is not None and (info.st_uid != owner or info.st_mode & 0o022):
                return None
            data = stream.read(LIMIT + 1)
        if len(data) > LIMIT:
            return None
        return validator(json.loads(data)) if validator else sanitize(json.loads(data), complete)
    except (OSError, ValueError, UnicodeError, RecursionError):
        return None


def shared_palette(root=SHARED_ROOT, root_uid=0):
    try:
        with shared_directory(root, root_uid) as (directory, owner):
            return read_json(PALETTE, dir_fd=directory, owner=owner)
    except OSError:
        return None


def xdg_dir(variable, fallback):
    value = os.environ.get(variable, "")
    return Path(value) if value and Path(value).is_absolute() else Path.home() / fallback


def user_sources():
    yield xdg_dir("XDG_CONFIG_HOME", ".config") / "quickshell" / PALETTE
    yield xdg_dir("XDG_CACHE_HOME", ".cache") / "quickshell" / PALETTE


def palette_from(sources, complete=True):
    for path in sources:
        result = read_json(path, complete=complete)
        if result is not None:
            return result
    return None


def read_legacy(path):
    """Do not follow a greeter config/cache directory symlink into a home."""
    path = Path(path)
    if not path.is_absolute() or ".." in path.parts:
        return None
    try:
        directory = os.open("/", DIR_FLAGS)
        try:
            for part in path.parts[1:-1]:
                child = os.open(part, DIR_FLAGS, dir_fd=directory)
                os.close(directory)
                directory = child
            return read_json(path.name, dir_fd=directory, complete=False)
        finally:
            os.close(directory)
    except OSError:
        return None


def login_palette(legacy_dir, root=SHARED_ROOT, root_uid=0):
    current = shared_palette(root, root_uid)
    if current is not None:
        return current
    config = xdg_dir("XDG_CONFIG_HOME", ".config") / "quickshell"
    for path in (Path(legacy_dir) / PALETTE, *user_sources(), config / "matugen-colors.default.json"):
        current = read_legacy(path)
        if current is not None:
            return current
    return {}


def write_snapshot(directory, filename, value):
    raw = (json.dumps(value, sort_keys=True) + "\n").encode("ascii")
    temp = f".snapshot-{secrets.token_hex(12)}.tmp"
    fd = os.open(temp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                 0o600, dir_fd=directory)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(raw)
            stream.flush()
            os.fchmod(stream.fileno(), 0o644)
            os.fsync(stream.fileno())
        # Replaces even an attacker-controlled symlink, never its target.
        os.replace(temp, filename, src_dir_fd=directory, dst_dir_fd=directory)
    finally:
        try:
            os.unlink(temp, dir_fd=directory)
        except FileNotFoundError:
            pass


def displays(host):
    # With -I, only add the trusted sibling modules, never the caller's cwd.
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import greeter_displays as outputs
    try:
        with shared_directory(outputs.ROOT) as (directory, owner):
            old = read_json(outputs.FILE, dir_fd=directory, owner=owner, validator=outputs.validate)
            if host:
                for block in outputs.render(host, old):
                    print(block)
                return True
            if owner != os.geteuid():
                return False
            rows = outputs.capture()
            if not rows:
                return False
            if rows != old:
                write_snapshot(directory, outputs.FILE, rows)
            return True
    except OSError:
        return False


def publish(root=SHARED_ROOT, root_uid=0, sources=None):
    """Unprivileged writer. A missing/unowned share is an ordinary no-op."""
    try:
        with shared_directory(root, root_uid) as (directory, owner):
            if owner != os.geteuid():
                return False
            if sources is None:
                sources = (*user_sources(), Path(__file__).resolve().parents[1] /
                           "matugen-colors.default.json")
            colors = palette_from(sources)
            if colors is None:
                return False
            if colors == read_json(PALETTE, dir_fd=directory, owner=owner):
                return True
            write_snapshot(directory, PALETTE, colors)
            return True
    except OSError:
        return False


def wallpaper_uri(legacy_dir):
    # Fixed local filenames only. A shared JSON snapshot can never set a URL.
    for directory in (legacy_dir, Path(__file__).absolute().parent):
        for suffix in ("jpg", "jpeg", "png", "webp"):
            path = directory / f"wallpaper.{suffix}"
            if path.is_file() and os.access(path, os.R_OK):
                return path.absolute().as_uri()
    return ""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subs = parser.add_subparsers(dest="action", required=True)
    reader = subs.add_parser("read")
    reader.add_argument("--legacy-dir", type=Path, default=Path("/var/lib/greeter"))
    reader.add_argument("--appearance", action="store_true")
    writer = subs.add_parser("publish")
    writer.add_argument("--require", action="store_true", help="fail if opt-in or palette is unavailable")
    subs.add_parser("outputs").add_argument("host", choices=("niri", "hyprland"))
    subs.add_parser("publish-displays").add_argument("--require", action="store_true")
    args = parser.parse_args()
    if args.action == "outputs":
        displays(args.host)
        return 0
    if args.action == "publish-displays":
        if not displays(None) and args.require:
            print("No selected publisher or active supported display.", file=sys.stderr)
            return 1
        return 0
    if args.action == "read":
        result = login_palette(args.legacy_dir)
        if args.appearance:
            result = dict(palette=result, wallpaper=wallpaper_uri(args.legacy_dir))
        print(json.dumps(result, sort_keys=True))
    elif not publish() and args.require:
        print("No writable greeter share or valid Fenestra palette.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
