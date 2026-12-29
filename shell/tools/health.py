"""Offline desktop health. No subprocesses, IPC, external requests or config imports."""
from collections import Counter
import json
import os
from pathlib import Path
import re
import shutil
import stat
import sys
import textwrap

PROC = Path("/proc")
PACMAN_DB = Path("/var/lib/pacman/local")
DAEMONS = {
    "pipewire": ("pipewire",),
    "bluetooth": ("bluetoothd", "/usr/lib/bluetooth/bluetoothd",
                  "/usr/libexec/bluetooth/bluetoothd", "/usr/libexec/bluetoothd"),
    "network": ("NetworkManager",),
    "wallpaper": ("awww-daemon", "swww-daemon"),
    "greeter": ("greetd",),
    "qs": ("qs", "quickshell"),
}
SYSTEM = {"bluetoothd", "NetworkManager", "greetd", "gdm", "gdm3", "sddm", "lightdm"}
USER = {"pipewire", "pipewire-pulse", "pulseaudio", "awww-daemon", "swww-daemon",
        "swaybg", "hyprpaper", "quickshell", "qs"}


def processes():
    """Only count known task names. Never read command lines or environments."""
    counts = Counter()
    try:
        for directory in PROC.iterdir():
            if not directory.name.isdecimal():
                continue
            try:
                name = (directory / "comm").read_text("ascii").rstrip("\n")
                if name in SYSTEM or (name in USER and directory.stat().st_uid == os.getuid()):
                    counts[name] += 1
            except (OSError, UnicodeError):
                continue  # process exited or /proc access restricted
    except OSError:
        pass
    return counts


def services(counts=None):
    """Hints only. A process could belong to another display or configuration."""
    if counts is None:
        counts = processes()
    return {key: ("running" if any(name in counts for name in names)
                  else "installed" if any(shutil.which(name) for name in names)
                  else "unknown") for key, names in DAEMONS.items()}


def sockets(backend):
    from hypr_ipc import hypr_socket_path

    runtime = Path(os.environ.get("XDG_RUNTIME_DIR", ""))
    display = os.environ.get("WAYLAND_DISPLAY", "")
    paths = {"Wayland": runtime / display if display else None}
    if backend == "niri":
        paths["Niri"] = Path(os.environ["NIRI_SOCKET"])
    elif backend == "hyprland":
        path = hypr_socket_path()
        paths["Hyprland"] = path
        paths["Hyprland events"] = path.with_name(".socket2.sock")

    def state(path):
        if not path or not path.is_absolute():
            return "unset"
        try:
            return "present" if stat.S_ISSOCK(path.stat().st_mode) else "not a socket"
        except FileNotFoundError:
            return "missing"
        except OSError:
            return "unreadable"

    return {name: state(path) for name, path in paths.items()}


def versions(target):
    from shell_updates import read_revision, RELEASE_BASE, valid_release_tag

    result = {"Python": ".".join(map(str, sys.version_info[:3])), "Fenestra base": "unknown",
              "revision": read_revision(target)[:12] or "unstamped"}
    try:
        fd = os.open(target / RELEASE_BASE, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
        with os.fdopen(fd, "rb") as stream:
            if stat.S_ISREG(os.fstat(fd).st_mode):
                tag = json.loads(stream.read(1024)).get("tag")
                if valid_release_tag(tag):
                    result["Fenestra base"] = tag
    except (OSError, ValueError, RecursionError, AttributeError):
        pass
    # Arch version hints from the local database only. Do not execute binaries
    # found on PATH, even for --version. The PATH and package builds can differ.
    try:
        for entry in PACMAN_DB.iterdir():
            match = re.fullmatch(r"(quickshell(?:-git)?|niri|hyprland|qt6-base|git)-"
                                 r"([0-9][0-9a-zA-Z.+_:~-]{1,63})", entry.name)
            if match:
                result[match[1] + " (Arch)"] = match[2]
    except OSError:
        pass
    return result


def report():
    from maintenance import diagnostic_report
    from in_shell_update import read_record, status_path, target_dir

    target = target_dir()
    info = diagnostic_report(target)
    counts = processes()
    backend = info["compositor"]
    info.update(versions=versions(target), services=services(counts), sockets=sockets(backend),
                sessionBus="set" if os.environ.get("DBUS_SESSION_BUS_ADDRESS") else "unset")
    try:
        info["lastUpdate"] = read_record(status_path()).get("phase", "unknown")
    except RecursionError:
        info["lastUpdate"] = "unknown"

    errors, warnings, actions = [], [], []
    config = '"${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"'
    if info["install"] == "missing":
        if target.exists() or target.is_symlink():
            errors.append(f"Unrecognized or incomplete configuration. Inspect first: ls -ld {config}")
        else:
            errors.append("Missing shell. Preview from checkout: ./install.sh --copy --dry-run")
    if info["lastUpdate"] in {"recovery-needed", "interrupted", "failed"}:
        errors.append("Check update recovery before restarting: see docs/FENESTRA-2.md")
    if backend == "unknown":
        errors.append("Missing or ambiguous desktop. Run fenestra doctor from Niri or Hyprland.")
    if any(value != "present" for value in info["sockets"].values()):
        errors.append("Check the session sockets. Reopen a terminal in the active Wayland session and run fenestra doctor.")
    tools = info["tools"]
    if sys.version_info < (3, 10) or not all(tools[name] for name in ("qs", "python3", "git")):
        errors.append("Core tools need qs, Python 3.10+ and git. Preview: ./install.sh --modules base --dry-run")
    if backend == "niri" and not tools["niri"]:
        errors.append("Niri CLI missing from PATH. Verify the session install: command -v niri")
    for name, status in info["settings"].items():
        if status in {"invalid", "unchecked"}:
            command = "ls -ld" if status == "unchecked" else "nano"
            errors.append(f"{name} {status}. Inspect: {command} {config}/{name}")
    if info["lockPam"] != "plausible":
        warnings.append("Check docs/CONFIGURATION.md before locking. No authentication tested.")
    if counts["qs"] + counts["quickshell"] > 1:
        warnings.append("Multiple Quickshell processes. Check duplicate autostarts across sessions.")
    if counts["pulseaudio"]:
        warnings.append("PulseAudio running. Check the audio server before changing it: pactl info")
    if sum(counts[name] for name in ("awww-daemon", "swww-daemon", "swaybg", "hyprpaper")) > 1:
        warnings.append("Multiple wallpaper processes. Check for duplicate startup entries.")
    if any(counts[name] for name in ("gdm", "gdm3", "sddm", "lightdm")):
        warnings.append("Another display manager is running. Inspect: systemctl status display-manager")
    if tools["qs"] and info["install"] != "missing":
        actions.append(f"Verify instances: qs list -p {config} --json --any-display")
        if not errors and info["services"]["qs"] != "running":
            actions.append(f"If none is running, start manually: qs -p {config}/shell.qml")
    modules = {"pipewire": ("pipewire",), "bluetooth": ("bluetoothctl",),
               "network": ("nmcli",), "wallpaper": ("awww", "swww"), "matugen": ("matugen",)}
    missing = {key: "|".join(commands) for key, commands in modules.items()
               if not any(tools[name] for name in commands)}
    if missing:
        actions.append("Preview optional features from checkout: ./install.sh --modules "
                       + ",".join(missing) + " --dry-run")
    info.update(errors=errors, warnings=warnings, actions=actions, missingModules=missing)
    return info


def doctor(as_json):
    info = report()
    if as_json:
        print(json.dumps(info, separators=(",", ":")))
    else:
        width = max(40, min(112, shutil.get_terminal_size().columns))

        def row(label, value):
            print(textwrap.fill(value, width, initial_indent=f"{label:<12}", subsequent_indent=" " * 12,
                                break_on_hyphens=False, break_long_words=False))

        def line(group):
            return "  ".join(f"{key} {value}" for key, value in info[group].items())

        print("Fenestra doctor  /  local checks only")
        row("Build", line("versions"))
        row("Install", f"{info['install']}  /  last update {info['lastUpdate']}")
        row("Session", f"{info['compositor']}  /  D-Bus address {info['sessionBus']}")
        row("Sockets", line("sockets") + " (file type only)")
        row("Services", "  ".join(f"{key}={value}" for key, value in info["services"].items()))
        row("", "Process names across displays or executable presence. No IPC.")
        row("Lock PAM", f"{info['lockPam']} (syntax only)")
        required = ["qs", "python3", "git"] + (["niri"] if info["compositor"] == "niri" else [])
        row("Required", "  ".join(name + (" OK" if info["tools"][name] else " missing") for name in required))
        missing = info["missingModules"].values()
        row("Optional", ("absent: " + ", ".join(missing) if missing else "module commands found")
            + " (all tools: fenestra doctor --json)")
        for message in info["errors"]:
            print("  [!] ", message)
        for message in info["warnings"]:
            print("  [i] ", message)
        for message in info["actions"]:
            print("  [>] ", message)
        print("Errors:", len(info["errors"]))
    return int(bool(info["errors"]))
