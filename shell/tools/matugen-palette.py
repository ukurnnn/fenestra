#!/usr/bin/env python3
"""Generate Fenestra-only palettes from Matugen's JSON output, without hooks."""
import argparse
import configparser
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

HEX = re.compile(r"#[0-9a-fA-F]{6}\Z")
# Keep the existing flat palette schema so Glass, Classic and the greeter work.
ROLES = {
    "bg": ("surface", "background"),
    "surface": ("surface_container", "surface_variant"),
    "surface1": ("surface_container_high", "surface_variant"),
    "overlay": ("outline",),
    "fg": ("on_surface", "on_background"),
    "fgMuted": ("on_surface_variant",),
    "accent": ("primary",),
    "accent2": ("secondary",),
    "red": ("error",),
    "sourceColor": ("source_color",),
    "materialBorder": ("outline_variant", "outline"),
    "materialPrimaryContainer": ("primary_container",),
    "materialOnPrimaryContainer": ("on_primary_container",),
    "materialOnPrimary": ("on_primary",),
}


def color_value(value, mode):
    """Matugen 4 wraps roles in mode -> color; older JSON used mode -> hex."""
    if isinstance(value, dict):
        value = value.get(mode, value.get("default", value))
    if isinstance(value, dict):
        value = value.get("color")
    return value.lower() if isinstance(value, str) and HEX.fullmatch(value) else None


def convert_palette(data, mode, defaults):
    if not isinstance(data, dict) or not isinstance(data.get("colors"), dict):
        raise ValueError("Matugen JSON has no colors object")
    colors = data["colors"]
    # Also accept older mode-first JSON.
    if mode in colors and isinstance(colors[mode], dict):
        colors = colors[mode]
    result = dict(defaults)
    # Semantic status colors stay distinguishable and legible in light mode.
    if mode == "light":
        result.update(green="#277746", yellow="#825700", orange="#a34500", mauve="#744793")
    # Status hues remain recognizable; use Matugen's error role for red.
    # Don't invent a seed from unrelated colors.
    for key, names in ROLES.items():
        value = next((v for name in names
                      if (v := color_value(colors.get(name), mode))), None)
        if value is None:
            if key == "sourceColor":  # older Matugen output omitted it
                continue
            raise ValueError(f"Matugen JSON missing valid {names[0]} role")
        result[key] = value
    return result


def wallpaper_path(config_path, home):
    """Read the selected Waypaper wallpaper; never select a random file."""
    cfg = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        with config_path.open(encoding="utf-8-sig") as file:
            cfg.read_file(file)
    except (OSError, configparser.Error) as exc:
        raise FileNotFoundError("Cannot read Waypaper configuration") from exc
    section = cfg["Settings"] if cfg.has_section("Settings") else cfg.defaults()
    raw = section.get("wallpaper", "").strip()
    if not raw:
        raise FileNotFoundError("Waypaper has no selected wallpaper")
    def expand(value):
        if value == "~" or value.startswith("~/"):
            return home / value[2:] if value != "~" else home
        return Path(value)
    p = expand(raw)
    if not p.is_absolute():
        folder = section.get("folder", "").strip()
        p = (expand(folder) if folder else home) / p
    if not p.is_file():
        raise FileNotFoundError("Selected Waypaper wallpaper does not exist")
    return p.resolve()


def atomic_write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    name = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                         prefix="." + path.name + "-", delete=False) as f:
            name = f.name
            f.write(text)
        os.replace(name, path)
        name = None
    finally:
        if name is not None:
            Path(name).unlink(missing_ok=True)


def generate(args, defaults):
    wallpaper = None
    if args.wallpaper:
        wallpaper = wallpaper_path(args.waypaper_config, Path.home())
        source = ["image", str(wallpaper)]
        scheme = args.scheme or "scheme-fidelity"
        # Higher-quality downsampling preserves color boundaries while Matugen
        # ranks the source colors itself. The first candidate is deterministic.
        extra = ["--resize-filter", "lanczos3", "--source-color-index", "0",
                 "--fallback-color", "#808080"]
    else:
        if not HEX.fullmatch(args.seed):
            raise ValueError("Invalid seed")
        source = ["color", "hex", args.seed]
        scheme = args.scheme or "scheme-tonal-spot"
        extra = []
    with tempfile.TemporaryDirectory(prefix="fenestra-matugen-") as tmp:
        config = Path(tmp) / "config.toml"
        config.write_text("[config]\n[templates]\n", encoding="utf-8")
        cmd = ["matugen", *source, "--config", str(config), "--dry-run",
               "--json", "hex", "--mode", args.mode, "--type", scheme, *extra]
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=30,
                              stdin=subprocess.DEVNULL, check=True)
    return convert_palette(json.loads(proc.stdout), args.mode, defaults), wallpaper


def main():
    home = Path.home()
    config_home = Path(os.environ.get("XDG_CONFIG_HOME") or home / ".config")
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--wallpaper", action="store_true")
    source.add_argument("--seed")
    source.add_argument("--custom-json")
    parser.add_argument("--mode", choices=("dark", "light"), default="dark")
    parser.add_argument("--scheme")
    parser.add_argument("--config-dir", type=Path, default=config_home / "quickshell")
    parser.add_argument("--waypaper-config", type=Path, default=config_home / "waypaper/config.ini")
    args = parser.parse_args()
    defaults = json.loads((Path(__file__).resolve().parents[1] / "matugen-colors.default.json").read_text())
    try:
        if args.custom_json is not None:
            palette = json.loads(args.custom_json)
            if not isinstance(palette, dict) or not all(
                isinstance(palette.get(k), str) and HEX.fullmatch(palette[k])
                for k in ("bg", "fg", "accent")
            ):
                raise ValueError("Invalid custom palette")
            wallpaper = None
        else:
            palette, wallpaper = generate(args, defaults)
    except FileNotFoundError as e:
        print(str(e), file=sys.stderr)
        return 2 if args.wallpaper and not isinstance(e.filename, str) else 3
    except (subprocess.CalledProcessError, subprocess.TimeoutExpired) as e:
        print(f"Matugen failed: {e}", file=sys.stderr)
        return 3
    except (ValueError, TypeError, KeyError) as e:
        print(f"Invalid palette: {e}", file=sys.stderr)
        return 4
    try:
        atomic_write(args.config_dir / "matugen-colors.json",
                     json.dumps(palette, indent=2, ensure_ascii=False) + "\n")
        # Path is only informational; palette has already been saved.
        if wallpaper is not None:
            try:
                atomic_write(args.config_dir / ".last-wallpaper-path", str(wallpaper))
            except OSError:
                pass
    except OSError as e:
        print(f"Could not save palette: {e}", file=sys.stderr)
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
