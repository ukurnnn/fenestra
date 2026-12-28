#!/usr/bin/env python3
"""Generate Fenestra-only palettes from Matugen's JSON output, without hooks."""
from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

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
    # These are decorative inks (e.g. the player's slider), not traffic-light
    # status colors. Without explicit values the UI would use pale dark-theme
    # fallbacks even on a light wallpaper. Old/custom palettes remain valid.
    result["teal"] = result["accent2"]
    result["sky"] = result["accent"]
    result["pink"] = color_value(colors.get("tertiary"), mode) or result["accent2"]
    return result


def wallpaper_path(config_path, home):
    """Read the selected Waypaper wallpaper; never select a random file."""
    import configparser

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


def parse_wallpaper_query(text):
    """awww JSON (current versions) or awww/swww's legacy text format."""
    try:
        data = json.loads(text)
    except ValueError:
        rows = []
        # Older daemon output: ': DP-3: 1920x1080, ... currently displaying: image: /path'
        for line in text.splitlines():
            match = re.match(r"^\s*:?\s*([^:]+):.*?currently displaying:\s*(image|color):\s*(.*)$", line)
            if match:
                rows.append((match[1].strip(), match[2], match[3].strip()))
        return rows
    if isinstance(data, dict):
        groups = [items for items in data.values() if isinstance(items, list)]
    elif isinstance(data, list):
        groups = [data]
    else:
        return []
    rows = []
    for group in groups:
        for item in group:
            if not isinstance(item, dict):
                continue
            name, display = item.get("name"), item.get("displaying")
            if not isinstance(name, str) or not isinstance(display, dict):
                continue
            for kind in ("image", "color"):
                if kind in display:
                    rows.append((name, kind, display[kind]))
    return rows


def query_live_wallpaper(output):
    """Use the actual daemon state. An authoritative non-image/missing file
    must never be replaced with a stale Waypaper configuration path."""
    for backend in ("awww", "swww"):
        commands = ([["query", "--json"], ["query", "--all", "--json"], ["query"]]
                    if backend == "awww" else [["query"]])
        rows = []
        for flags in commands:
            try:
                result = subprocess.run([backend, *flags], capture_output=True, text=True,
                                        timeout=2, stdin=subprocess.DEVNULL)
            except FileNotFoundError:
                # The executable is absent. Other flags cannot help.
                break
            except (OSError, subprocess.TimeoutExpired):
                continue
            if result.returncode == 0:
                rows = parse_wallpaper_query(result.stdout)
                if rows:
                    break
        if not rows:
            continue
        selected = [row for row in rows if row[0] == output] if output else rows
        if not selected:
            raise FileNotFoundError(f"{backend} reports no wallpaper for output {output}")
        # Multiple namespaces may report distinct images for the same output;
        # do not arbitrarily choose when the requested screen is ambiguous.
        unique = {(kind, str(value)) for _, kind, value in selected}
        if len(unique) != 1:
            if not output:
                # The Control Center supplies its actual screen name. For CLI
                # users, ask for --output rather than guessing a monitor.
                raise FileNotFoundError(f"{backend} has different wallpapers; specify --output")
            raise FileNotFoundError(f"{backend} reports ambiguous wallpapers for {output}")
        kind, value = next(iter(unique))
        if kind != "image":
            raise FileNotFoundError(f"{backend} reports a solid color instead of an image")
        path = Path(value).expanduser()
        if not path.is_file():
            raise FileNotFoundError(f"{backend} reports an unavailable wallpaper image")
        return path.resolve(), backend
    return None


def resolve_wallpaper(args):
    if not args.waypaper_only:
        live = query_live_wallpaper(args.output)
        if live is not None:
            return live
    return wallpaper_path(args.waypaper_config, Path.home()), "waypaper"


def wallpaper_identity(path, backend, args):
    stat = path.stat()
    return {"version": 3, "path": str(path), "backend": backend,
            "size": stat.st_size, "mtime_ns": stat.st_mtime_ns, "ctime_ns": stat.st_ctime_ns,
            "inode": stat.st_ino, "device": stat.st_dev,
            "mode": args.mode, "scheme": args.scheme or "scheme-fidelity"}


def palette_digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def probe_changed(args, identity):
    try:
        marker = json.loads((args.config_dir / ".last-wallpaper-source.json").read_text())
        return marker.get("source") != identity or marker.get("palette_sha256") != palette_digest(
            args.config_dir / "matugen-colors.json")
    except (OSError, ValueError, AttributeError):
        return True


def atomic_write(path, text):
    import tempfile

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


def wallpaper_sample(path):
    """Small area-weighted first frame; never needed by the cheap change probe."""
    try:
        from PIL import Image
    except ImportError:
        import shutil

        # ffmpeg is already used by Fenestra. Restrict its input to the image
        # on stdin; no network, playlists, subprocess hooks or file outputs.
        if not shutil.which("ffmpeg"):
            return b""
        try:
            with path.open("rb") as source:
                out = subprocess.run(
                    ["ffmpeg", "-v", "error", "-nostdin", "-threads", "1",
                     "-max_pixels", "50000000", "-protocol_whitelist", "pipe",
                     "-f", "image2pipe", "-i", "pipe:0", "-frames:v", "1",
                     "-vf", "scale=64:64:flags=area", "-threads", "1", "-f",
                     "rawvideo", "-pix_fmt", "rgba", "pipe:1"],
                    stdin=source, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                    timeout=4, check=True)
            return out.stdout if len(out.stdout) == 64 * 64 * 4 else b""
        except (OSError, subprocess.SubprocessError):
            return b""
    try:
        with Image.open(path) as image:
            if image.width * image.height > 50_000_000:
                return b""
            image.draft("RGB", (64, 64))  # decode large JPEGs at smaller resolution
            # Preserve alpha when thumbnailing indexed images. Resizing P/1
            # directly uses nearest-neighbour regardless of the requested filter.
            if image.mode in ("P", "1"):
                image = image.convert("RGBA")
            image.thumbnail((64, 64), Image.Resampling.BOX)
            return image.convert("RGBA").tobytes()
    except (OSError, ValueError, Image.DecompressionBombError):
        return b""


def wallpaper_hint(path):
    """Use a measured fallback, not gray. Only bypass candidate ranking for
    an overwhelmingly uniform, muted field (e.g. snow with 1% neon detail).
    Colorful and genuinely multi-color scenes keep Matugen's normal ranking.
    """
    raw = wallpaper_sample(path)
    pixels = Counter((r, g, b) for r, g, b, a in zip(raw[::4], raw[1::4], raw[2::4], raw[3::4])
                     if a >= 128)
    total = sum(pixels.values())
    if not total:
        return "#808080", False
    # Find the sampled color nearest the component medians. Unlike an average,
    # this cannot synthesize an unrelated gray/brown between two color fields.
    med = []
    for channel in range(3):
        hist = [0] * 256
        for rgb, count in pixels.items():
            hist[rgb[channel]] += count
        acc = 0
        for value, count in enumerate(hist):
            acc += count
            if acc * 2 >= total:
                med.append(value)
                break
    seed = min(pixels, key=lambda p: sum((v - m) ** 2 for v, m in zip(p, med)))
    near = sum(n for rgb, n in pixels.items() if max(abs(x - y) for x, y in zip(rgb, seed)) <= 24)
    muted_field = max(seed) - min(seed) <= 24 and near >= total * 0.95
    return "#%02x%02x%02x" % seed, muted_field


def generate(args, defaults, wallpaper=None):
    import tempfile

    if args.wallpaper:
        if wallpaper is None:
            wallpaper, _ = resolve_wallpaper(args)
        fallback, muted_field = wallpaper_hint(wallpaper)
        scheme = args.scheme or "scheme-fidelity"
        if muted_field:
            source, extra = ["color", "hex", fallback], []
        else:
            source = ["image", str(wallpaper)]
            extra = ["--resize-filter", "lanczos3", "--source-color-index", "0",
                     "--fallback-color", fallback]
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


def parse_args(argv):
    # Settings sends this exact read-only request every five seconds. Avoid
    # constructing the general CLI and its help formatter on every tick.
    match argv:
        case ["--wallpaper", "--probe", "--mode", ("dark" | "light") as mode,
              "--config-dir", config, "--output", output, "--waypaper-config", waypaper] \
                if not any(value.startswith("-") for value in (config, output, waypaper)):
            from types import SimpleNamespace

            return SimpleNamespace(wallpaper=True, probe=True, mode=mode, scheme=None,
                                   seed=None, custom_json=None, config_dir=Path(config), output=output,
                                   waypaper_config=Path(waypaper), waypaper_only=False)

    import argparse

    home = Path.home()
    config_home = Path(os.environ.get("XDG_CONFIG_HOME") or home / ".config")
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--wallpaper", action="store_true")
    source.add_argument("--seed")
    source.add_argument("--custom-json")
    parser.add_argument("--mode", choices=("dark", "light"), default="dark")
    parser.add_argument("--scheme")
    parser.add_argument("--output", default="", help="Display whose live wallpaper to sample")
    parser.add_argument("--waypaper-only", action="store_true", help="Explicitly use Waypaper configuration rather than querying live daemons")
    parser.add_argument("--probe", action="store_true", help="Check if the wallpaper palette is stale (exit 10 = changed, 0 = unchanged)")
    parser.add_argument("--config-dir", type=Path, default=config_home / "quickshell")
    parser.add_argument("--waypaper-config", type=Path, default=config_home / "waypaper/config.ini")
    args = parser.parse_args(argv)
    if args.probe and not args.wallpaper:
        parser.error("--probe requires --wallpaper")
    return args


def main():
    args = parse_args(sys.argv[1:])
    identity = None
    wallpaper = None
    try:
        if args.wallpaper:
            wallpaper, backend = resolve_wallpaper(args)
            identity = wallpaper_identity(wallpaper, backend, args)
            if args.probe:
                return 10 if probe_changed(args, identity) else 0
        if args.custom_json is not None:
            palette = json.loads(args.custom_json)
            if not isinstance(palette, dict) or not all(
                isinstance(palette.get(k), str) and HEX.fullmatch(palette[k])
                for k in ("bg", "fg", "accent")
            ):
                raise ValueError("Invalid custom palette")
            wallpaper = None
        else:
            defaults = json.loads((Path(__file__).resolve().parents[1] / "matugen-colors.default.json").read_text())
            palette, wallpaper = generate(args, defaults, wallpaper)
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
        # Do not publish a palette for an image already replaced while
        # Matugen was running. The next probe will retry the current image.
        if identity is not None:
            current, backend = resolve_wallpaper(args)
            if wallpaper_identity(current, backend, args) != identity:
                return 7
        palette_path = args.config_dir / "matugen-colors.json"
        text = json.dumps(palette, indent=2, ensure_ascii=False) + "\n"
        atomic_write(palette_path, text)
        # Path is only informational; palette has already been saved.
        if wallpaper is not None:
            try:
                atomic_write(args.config_dir / ".last-wallpaper-path", str(wallpaper))
                atomic_write(args.config_dir / ".last-wallpaper-source.json",
                             json.dumps({"source": identity,
                                         "palette_sha256": hashlib.sha256(text.encode("utf-8")).hexdigest()}))
            except OSError:
                pass
    except FileNotFoundError as e:
        print(str(e), file=sys.stderr)
        return 2
    except OSError as e:
        print(f"Could not save palette: {e}", file=sys.stderr)
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
