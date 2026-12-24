#!/usr/bin/env python3
"""Read-only validation of desktop entries already discovered by Quickshell.

Do not execute the desktop entry or guess which arbitrary command arguments
are required files. Explicit TryExec, missing launch executables, hidden
desktop entries and a known PortProton shortcut format are sufficient.
"""
import configparser
import json
import os
from pathlib import Path
import re
import shutil
import stat
import sys

MAX_REQUEST = 4 * 1024 * 1024
MAX_DESKTOP = 1024 * 1024


def desktop_roots():
    home = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    if not os.path.isabs(home):
        home = os.path.expanduser("~/.local/share")
    system = os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    return [Path(p) / "applications" for p in (home, *system.split(":")) if os.path.isabs(p)]


def inventory(roots):
    """Desktop file ID is relative to applications/, with '/' replaced by '-'."""
    files = {}
    complete = True

    def incomplete(error):
        nonlocal complete
        # A missing XDG root is normal; inaccessible roots cannot prove absence.
        if not isinstance(error, FileNotFoundError):
            complete = False

    for root in roots:
        for folder, dirs, names in os.walk(root, onerror=incomplete, followlinks=False):
            dirs.sort()
            for name in sorted(names):
                if not name.endswith(".desktop"):
                    continue
                path = Path(folder) / name
                key = str(path.relative_to(root)).replace(os.sep, "-")
                # User overrides system entries, including Hidden=true.
                files.setdefault(key, path)
    return files, complete


def desktop_fields(path):
    """Read only small regular desktop files; exported Flatpak symlinks are valid."""
    if path is None:
        return None
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
        with os.fdopen(fd, "rb") as f:
            s = os.fstat(f.fileno())
            if not stat.S_ISREG(s.st_mode) or s.st_size > MAX_DESKTOP:
                return None
            raw = f.read(MAX_DESKTOP + 1)
        if len(raw) > MAX_DESKTOP:
            return None
        parser = configparser.ConfigParser(interpolation=None, strict=False, delimiters=("=",))
        parser.optionxform = str
        parser.read_string(raw.decode("utf-8-sig"))
        return parser["Desktop Entry"]
    except (OSError, ValueError, KeyError, configparser.Error):
        return None


def absent(path):
    """Treat proven absence differently from an inaccessible/mounted location."""
    try:
        os.stat(path)
        return False
    except (FileNotFoundError, NotADirectoryError):
        return True
    except OSError:
        return False


def executable(token):
    if not token:
        return False
    if os.path.isabs(token):
        # If access to the filesystem is indeterminate, do not lose an app.
        try:
            s = os.stat(token)
            return stat.S_ISREG(s.st_mode) and os.access(token, os.X_OK)
        except (FileNotFoundError, NotADirectoryError):
            return False
        except OSError:
            return True
    return shutil.which(token) is not None


def unescape(value):
    replacements = {"s": " ", "n": "\n", "t": "\t", "r": "\r", "\\": "\\"}
    return re.sub(r"\\([sntr\\])", lambda m: replacements[m[1]], value)


def portproton_shortcut(command):
    """Recognize only PortProton's generated start.sh <absolute exe> shortcut.

    A generic env/wine/sh/Steam/Flatpak argument is not proof of an installed
    file and must never be treated as one.
    """
    args = list(command)
    if args and Path(args[0]).name == "env":
        args.pop(0)
        while args and re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*=.*", args[0]):
            args.pop(0)
    if len(args) < 2:
        return None
    script, target = args[:2]
    suffix = "/portproton/data/scripts/start.sh"
    if (os.path.isabs(script) and os.path.normpath(script).casefold().endswith(suffix)
            and os.path.isabs(target) and target.casefold().endswith(".exe")):
        return script, target
    return None


def validate(entries, previous, roots):
    files, complete = inventory(roots)
    known, invalid = [], {}
    prior = set(previous)
    for entry in entries:
        if not isinstance(entry, dict) or not isinstance(entry.get("id"), str):
            continue
        key = entry["id"]
        desktop_id = key if key.endswith(".desktop") else key + ".desktop"
        path = files.get(desktop_id)
        # Native model entries not resolved in XDG dirs may be legitimate
        # nonstandard exports. Only invalidate a missing desktop file when
        # this instance previously confirmed it, and inventory was readable.
        if path is not None or key in prior:
            known.append(key)
        if complete and key in prior and (path is None or absent(path)):
            invalid[key] = "desktop-missing"
            continue

        fields = desktop_fields(path)
        if fields is not None:
            if fields.get("Hidden", "").lower() == "true" or fields.get("NoDisplay", "").lower() == "true":
                invalid[key] = "hidden"
                continue
            try_exec = unescape(fields.get("TryExec", "").strip())
            if try_exec and not executable(try_exec):
                invalid[key] = "try-exec"
                continue

        command = entry.get("command", [])
        if not isinstance(command, list) or not all(isinstance(arg, str) for arg in command):
            continue
        # D-Bus activation can be valid even without a runnable Exec fallback.
        dbus = fields is not None and fields.get("DBusActivatable", "").lower() == "true"
        if dbus:
            continue
        if command and (fields is not None or os.path.isabs(command[0])) and not executable(command[0]):
            invalid[key] = "exec-missing"
            continue
        shortcut = portproton_shortcut(command)
        if shortcut:
            script, target = shortcut
            if not executable(script):
                invalid[key] = "portproton-wrapper-missing"
            elif absent(target):
                invalid[key] = "portproton-target-missing"
    return {"known": known, "invalid": invalid}


def main():
    raw = sys.stdin.buffer.readline(MAX_REQUEST + 1)
    if len(raw) > MAX_REQUEST:
        raise ValueError("request too large")
    request = json.loads(raw)
    entries, previous = request["entries"], request.get("known", [])
    if not isinstance(entries, list) or not isinstance(previous, list) or not all(isinstance(k, str) for k in previous):
        raise ValueError("invalid catalog request")
    print(json.dumps(validate(entries, previous, desktop_roots()), ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, RecursionError):
        sys.exit(1)
