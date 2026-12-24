#!/usr/bin/env python3
"""Portable Theme Studio recipes. Reading a recipe never applies it."""
import json
import math
import os
from pathlib import Path
import re
import stat
import sys
import tempfile

KIND = "fenestra.theme-studio"
VERSION = 1
MAX_BYTES = 16_384
SUFFIX = ".fenestra-look.json"
STYLES = ("glass", "classic", "material")
FONTS = ("JetBrainsMono Nerd Font", "FiraCode Nerd Font", "Hack Nerd Font",
         "CaskaydiaCove Nerd Font", "SauceCodePro Nerd Font", "MesloLGS Nerd Font")
PALETTES = ("", "stone-trio", "kanagawa", "nord", "rose-pine", "catppuccin-latte", "solarized-light")
SCHEMA = {"kind", "version", "style", "font", "scale", "palette"}


def shelf():
    root = Path(os.environ.get("XDG_DATA_HOME", ""))
    if not root.is_absolute():
        root = Path.home() / ".local" / "share"
    return root / "fenestra" / "studio"


def validated(obj):
    if (not isinstance(obj, dict) or set(obj) != SCHEMA or obj.get("kind") != KIND
            or type(obj.get("version")) is not int or obj["version"] != VERSION
            or obj["style"] not in STYLES or obj["palette"] not in PALETTES
            or obj["font"] not in FONTS or type(obj["scale"]) not in (int, float)
            or not math.isfinite(obj["scale"]) or not 0.8 <= obj["scale"] <= 1.5):
        raise ValueError("unsupported preset")
    return obj


def parse(raw):
    if len(raw) > MAX_BYTES:
        raise ValueError("preset is too large")
    return validated(json.loads(raw))


def valid_name(name):
    return bool(isinstance(name, str) and re.fullmatch(r"[^\W_][\w .-]{0,63}", name)
                and name == name.rstrip(" ."))


def store(name, obj):
    if not valid_name(name):
        raise ValueError("invalid name")
    data = json.dumps(validated(obj), ensure_ascii=False, indent=2) + "\n"
    folder = shelf()
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    path = folder / (name + SUFFIX)
    # Readers never see a partial document. link() creates the destination
    # exclusively, including when a second writer submits the same name.
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=folder) as temp:
        temp.write(data)
        temp.flush()
        os.fsync(temp.fileno())
        os.link(temp.name, path)
    return path


def names():
    try:
        return sorted((entry.name[:-len(SUFFIX)] for entry in shelf().iterdir()
                       if entry.name.endswith(SUFFIX) and valid_name(entry.name[:-len(SUFFIX)])
                       and not entry.is_symlink() and entry.is_file()), key=str.casefold)
    except FileNotFoundError:
        return []


def read_path(path):
    # Only actual files, not a pipe/device or a directory. O_NONBLOCK also
    # avoids a race with a FIFO replacing an earlier directory entry.
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as f:
        st = os.fstat(f.fileno())
        if not stat.S_ISREG(st.st_mode) or st.st_size > MAX_BYTES:
            raise ValueError("not a regular preset file")
        return parse(f.read(MAX_BYTES + 1))


def catalog():
    """Summaries are read through the same bounded, no-symlink validator as load."""
    result = []
    for name in names():
        try:
            preset = read_path(shelf() / (name + SUFFIX))
        except (OSError, ValueError, RecursionError, OverflowError):
            preset = None
        result.append({"name": name, "preset": preset})
    return {"names": [entry["name"] for entry in result], "entries": result}


def main(args):
    if args == ["list"]:
        return {**catalog(), "folder": str(shelf())}
    if len(args) == 3 and args[0] == "save":
        return {"path": str(store(args[1], parse(args[2]))), **catalog()}
    if len(args) == 2 and args[0] in ("load", "import"):
        if args[0] == "load":
            if not valid_name(args[1]):
                raise ValueError("invalid name")
            path = shelf() / (args[1] + SUFFIX)
        else:
            path = Path(args[1]).expanduser()
            if not path.is_absolute():
                raise ValueError("absolute path required")
        return {"preset": read_path(path)}
    raise ValueError("usage: list | save NAME JSON | load NAME | import PATH")


if __name__ == "__main__":
    try:
        print(json.dumps(main(sys.argv[1:]), ensure_ascii=False))
    except FileExistsError:
        sys.exit(3)
    except FileNotFoundError:
        sys.exit(4)
    except (ValueError, RecursionError, OverflowError):
        sys.exit(2)
    except OSError:
        sys.exit(5)
