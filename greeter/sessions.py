"""List installed, launchable Wayland login sessions for the greetd UI.

Parse system desktop entries as argv. Never evaluate an entry in a shell and
never invent a compositor command when a machine has no matching session.
"""
import configparser
import json
import os
from pathlib import Path
import shlex
import shutil


def is_executable(name):
    # Desktop Entry Exec may name a PATH command or an absolute path, not a
    # path relative to the login manager's implementation-defined directory.
    return bool(name and ("/" not in name or os.path.isabs(name)) and shutil.which(name))


def load_entry(path):
    parser = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        parser.read_string(path.read_text(encoding="utf-8"))
        entry = parser["Desktop Entry"]
        if (entry.get("Type") != "Application" or entry.getboolean("Hidden", False)
                or entry.getboolean("NoDisplay", False)):
            return None
        name = entry["Name"].strip()
        required = entry.get("TryExec", "").strip()
        if not name or (required and not is_executable(required)):
            return None
        argv = []
        for arg in shlex.split(entry["Exec"], posix=True):
            if arg in ("%f", "%F", "%u", "%U"):
                continue  # no file/URL arguments requested for a login
            if arg == "%i":
                if entry.get("Icon"):
                    argv.extend(["--icon", entry["Icon"]])
                continue
            if arg == "%c":
                argv.append(name)
            elif arg == "%k":
                argv.append(str(path))
            elif "%" in arg.replace("%%", ""):
                return None  # unsupported field code; do not guess an invocation
            else:
                argv.append(arg.replace("%%", "%"))
        if not argv or not is_executable(argv[0]):
            return None
        desktops = [x.strip() for x in entry.get("DesktopNames", "").split(";") if x.strip()]
        return {"id": path.stem, "name": name, "argv": argv,
                "desktop": ":".join(desktops) or path.stem}
    except (OSError, UnicodeError, KeyError, ValueError, configparser.Error):
        return None


def sessions():
    data_dirs = os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    seen = set()
    result = []
    for dirname in data_dirs.split(":"):
        if not os.path.isabs(dirname):
            continue
        for path in sorted((Path(dirname) / "wayland-sessions").glob("*.desktop")):
            if path.name in seen:
                continue
            seen.add(path.name)  # a hidden higher-precedence entry masks the lower one
            record = load_entry(path)
            if record:
                result.append(record)
    return sorted(result, key=lambda row: (row["name"].casefold(), row["id"]))


if __name__ == "__main__":
    print(json.dumps(sessions(), ensure_ascii=False))
