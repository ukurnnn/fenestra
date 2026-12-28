"""Translate a bounded list of active outputs, never a user's compositor config."""
import json
from pathlib import Path
import re
import subprocess

ROOT = Path("/var/lib/fenestra-greeter-displays")
FILE = "outputs.json"
CONNECTOR = re.compile(r"[A-Za-z][A-Za-z0-9._-]{0,62}")
TRANSFORMS = ("normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270")
NIRI_TRANSFORMS = ("Normal", "90", "180", "270", "Flipped", "Flipped90", "Flipped180", "Flipped270")


def valid(row):
    if not isinstance(row, dict) or set(row) != {"name", "width", "height", "millihertz", "scale", "transform"}:
        return False
    name = row["name"]
    return (isinstance(name, str) and CONNECTOR.fullmatch(name) is not None
            and name.lower() not in ("all", "preferred", "auto", "current")
            and all(type(row[k]) is int and 320 <= row[k] <= 16384 for k in ("width", "height"))
            and type(row["millihertz"]) is int and 10000 <= row["millihertz"] <= 1000000
            and type(row["scale"]) in (int, float) and 0.5 <= row["scale"] <= 4
            and min(row["width"], row["height"]) / row["scale"] >= 320
            and type(row["transform"]) is int and 0 <= row["transform"] < len(TRANSFORMS))


def validate(rows):
    if not isinstance(rows, list) or not 1 <= len(rows) <= 16 or not all(map(valid, rows)):
        return None
    if len({r["name"].lower() for r in rows}) != len(rows):
        return None
    return sorted(rows, key=lambda row: row["name"])


def snapshot(host, data):
    rows = []
    if host == "niri" and isinstance(data, dict):
        for name, output in data.items():
            if not isinstance(output, dict) or output.get("is_custom_mode"):
                continue
            index, modes, logical = output.get("current_mode"), output.get("modes"), output.get("logical")
            if not (type(index) is int and isinstance(modes, list) and 0 <= index < len(modes)
                    and isinstance(modes[index], dict) and isinstance(logical, dict)):
                continue
            mode = modes[index]
            transform = logical.get("transform")
            if transform not in NIRI_TRANSFORMS:
                continue
            rows.append(dict(name=name, width=mode.get("width"), height=mode.get("height"),
                             millihertz=mode.get("refresh_rate"), scale=logical.get("scale"),
                             transform=NIRI_TRANSFORMS.index(transform)))
    elif host == "hyprland" and isinstance(data, list):
        for output in data:
            if not isinstance(output, dict) or output.get("disabled"):
                continue
            hz = output.get("refreshRate")
            if type(hz) not in (int, float) or not 10 <= hz <= 1000:
                continue
            rows.append(dict(name=output.get("name"), width=output.get("width"), height=output.get("height"),
                             millihertz=round(hz * 1000), scale=output.get("scale"), transform=output.get("transform")))
    return validate([row for row in rows if valid(row)])


def capture():
    # Only called from the desktop publisher. No compositor IPC during login.
    from hypr_ipc import selected_backend
    host = selected_backend()
    if host == "unknown":
        return None
    cmd = ["niri", "msg", "-j", "outputs"] if host == "niri" else ["hyprctl", "-j", "monitors"]
    try:
        return snapshot(host, json.loads(subprocess.check_output(cmd, timeout=3)))
    except (OSError, ValueError, RecursionError, subprocess.SubprocessError):
        return None


def render(host, rows):
    # No disabled outputs, modelines, shell commands, geometry or wildcard rules.
    # An absent connector has no effect; the compositor places live outputs.
    for row in validate(rows) or ():
        name, transform = row["name"], row["transform"]
        mode = f'{row["width"]}x{row["height"]}@{row["millihertz"] / 1000:.3f}'
        scale = f'{row["scale"]:.6f}'.rstrip("0").rstrip(".")
        if host == "niri":
            yield (f'output "{name}" {{\n    mode "{mode}"\n    scale {scale}\n'
                   f'    transform "{TRANSFORMS[transform]}"\n}}')
        elif host == "hyprland":
            yield (f'hl.monitor({{ output = "{name}", mode = "{mode}", position = "auto", '
                   f'scale = {scale}, transform = {transform} }})')
