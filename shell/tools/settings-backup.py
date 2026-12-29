#!/usr/bin/env python3
import copy
import importlib.util
import fcntl
from pathlib import Path
import shutil
import tempfile
import json
import math
import os
import re
import sys
import time

THEME_FILES = ["ui-style.json", "font-config.json", "matugen-colors.json", "color-presets.json"]
FILES = THEME_FILES + [
    "widget-config.json",
    "dock-config.json",
    "bar-config.json",
    "monitor-layouts.json",
    "notification-config.json",
    "screenshot-config.json",
    "profile-rules.json",
    "automation.json",
]
# Schema versions written on import. Must match the defaults files and
# Theme.qml (uiStyleVersion) / BarConfig.qml (configVersion); tests check the defaults.
UI_STYLE_VERSION = 7
BAR_CONFIG_VERSION = 6
# Backups written before the rename carry "zabava"; keep accepting them on import.
APP_ID = "fenestra"
LEGACY_APP_IDS = ("zabava",)
# Must match BarConfig.qml moduleMeta (tests/test_settings_backup.py checks this).
MODULES = ["workspaces", "window", "mpris", "clock", "volume", "sysmon", "updates", "layout", "network", "tray", "power"]


def sanitize_focus_rules(raw):
    spec = importlib.util.spec_from_file_location("fenestra_notification_focus",
        Path(__file__).resolve().with_name("notification_focus.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.sanitize_rules(raw)


def read_json(path):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def default_name(name):
    return name[:-5] + ".default.json"


def load_defaults(repo_dir, name):
    try:
        obj = read_json(os.path.join(repo_dir, default_name(name)))
        if isinstance(obj, dict):
            return obj
    except Exception:
        pass
    return {}


def number(v, lo, hi):
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        return None
    v = float(v)
    if not math.isfinite(v):
        return None
    return max(lo, min(hi, v))


def monitor_layouts(obj):
    """Match MonitorProfiles.js without filling in absent per-output overrides."""
    if type(obj.get("version")) is not int or obj["version"] != 1 or not isinstance(obj.get("profiles"), dict):
        raise ValueError("Invalid monitor layout")

    def valid_id(key):
        return isinstance(key, str) and re.fullmatch(r"(edid|port):[^\x00-\x20\x7f]{1,512}", key)

    profiles = {}
    edges = ("left", "right", "top", "bottom")
    corners = ("top-left", "top-right", "bottom-left", "bottom-right", "custom")
    choices = {
        "bar": dict(position=edges, style=("islands", "dynamic", "full", "monolithic"),
                    workspaceStyle=("pills", "beads", "tabs")),
        "dock": dict(position=edges),
        "island": dict(position=edges),
        "clock": dict(position=corners, style=("digital", "analog", "minimal")),
        "stats": dict(position=corners, mode=("rings", "graph", "minimal"), orientation=("row", "column")),
        "extensions": dict(position=("auto", "left", "right")),
        "grid": dict(size=(16, 24, 32, 48, 64)),
    }
    flags = {"bar": ("compact", "showSeconds"), "dock": ("magnification",), "island": ("compact",),
             "clock": ("showSeconds",), "grid": ("visible", "snap")}
    for key, raw in obj["profiles"].items():
        if not valid_id(key) or not isinstance(raw, dict):
            continue
        profile = {}
        for part, enums in choices.items():
            src = raw.get(part)
            if not isinstance(src, dict):
                continue
            item = {k: src[k] for k, values in enums.items() if src.get(k) in values}
            for k in flags.get(part, ()) + (() if part == "grid" else ("enabled",)):
                if isinstance(src.get(k), bool):
                    item[k] = src[k]
            if part in ("clock", "stats"):
                for k, lo, hi in (("x", 0, 1), ("y", 0, 1), ("scale", 0.7, 1.8)):
                    value = number(src.get(k), lo, hi)
                    if value is not None:
                        item[k] = value
            elif part == "dock":
                for k, low, high in (("iconSize", 24, 56), ("zoomPercent", 10, 100),
                                     ("zoomRadius", 2, 5), ("zoomSpeed", 50, 200)):
                    if type(src.get(k)) is int:
                        item[k] = max(low, min(high, src[k]))
                if isinstance(src.get("pinnedApps"), list):
                    pins = []
                    for entry in src["pinnedApps"]:
                        pin = entry.strip().lower() if isinstance(entry, str) else ""
                        if not pin or len(pin) > 255 or re.search(r"[\x00-\x1f\x7f/]", pin):
                            continue
                        if not pin.endswith(".desktop"):
                            pin += ".desktop"
                        if pin not in pins:
                            pins.append(pin)
                        if len(pins) >= 128:
                            break
                    item["pinnedApps"] = pins
            elif part == "bar":
                hidden = src.get("hiddenModules")
                if isinstance(hidden, list):
                    item["hiddenModules"] = [m for m in MODULES if m in hidden]
                order = src.get("moduleOrder")
                sections = ("left", "center", "right")
                if isinstance(order, dict) and all(isinstance(order.get(k), list) for k in sections):
                    seen = set()
                    item["moduleOrder"] = {}
                    for section in sections:
                        group = []
                        for module in order[section]:
                            if module in MODULES and module not in seen:
                                group.append(module)
                                seen.add(module)
                        item["moduleOrder"][section] = group
            if item:
                profile[part] = item
        if profile:
            profiles[key] = profile
        if len(profiles) >= 64:
            break
    target = obj.get("targetId")
    return dict(version=1, profiles=profiles, targetId=target if valid_id(target) else "")


def sanitize(name, obj, defaults):
    if name == "monitor-layouts.json":
        return monitor_layouts(obj)
    base = copy.deepcopy(defaults) if isinstance(defaults, dict) else {}
    out = base
    if name == "automation.json":
        spec = importlib.util.spec_from_file_location("fenestra_automation_settings",
            Path(__file__).resolve().with_name("automation_settings.py"))
        store = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(store)
        # Import preferences, not fresh authority to execute a restored rule.
        return dict(obj, enabled=False) if store.valid(obj) else store.DEFAULT.copy()
    if name in ("bar-config.json", "dock-config.json"):
        def valid_output(key):
            return (isinstance(key, str) and 0 < len(key) <= 128 and key.strip() == key
                    and not re.search(r"[\x00-\x1f\x7f]", key)
                    and key not in {"__proto__", "prototype", "constructor"})
        preferred = obj.get("preferredOutput")
        out["preferredOutput"] = preferred if valid_output(preferred) else ""
        out["outputProfiles"] = {}
        raw = obj.get("outputProfiles")
        if isinstance(raw, dict):
            for key, src in raw.items():
                if len(out["outputProfiles"]) >= 64:
                    break
                if not valid_output(key) or not isinstance(src, dict):
                    continue
                profile = {}
                if src.get("position") in ("top", "bottom", "left", "right"):
                    profile["position"] = src["position"]
                if isinstance(src.get("enabled"), bool):
                    profile["enabled"] = src["enabled"]
                size = src.get("iconSize")
                if name == "dock-config.json" and type(size) is int and 24 <= size <= 56:
                    profile["iconSize"] = size
                if profile:
                    out["outputProfiles"][key] = profile
    if name == "ui-style.json":
        out["uiStyleVersion"] = UI_STYLE_VERSION
        style = obj.get("uiStyle")
        if style not in ("glass", "classic", "material"):
            if style == "obsidian" or obj.get("glassPreset") == "obsidian":
                style = "material"
            else:
                style = "glass" if obj.get("glassEnabled") is True else "classic"
        out["uiStyle"] = style
        try:
            ver = int(obj.get("uiStyleVersion", 1))
        except Exception:
            ver = 1
        if ver < 4:
            out["glassOpacity"] = 0.75
            out["glassHighlightStrength"] = 1.0
            out["glassBorderStrength"] = 1.0
            out["glassPreset"] = "balanced"
        else:
            for key, lo, hi in [
                ("glassOpacity", 0.5, 1.0),
                ("glassHighlightStrength", 0.0, 1.0),
                ("glassBorderStrength", 0.0, 1.0),
            ]:
                if key in obj:
                    v = number(obj.get(key), lo, hi)
                    if v is not None:
                        out[key] = v
            if obj.get("glassPreset") in ("", "light", "balanced", "strong"):
                out["glassPreset"] = obj["glassPreset"]
        for key in ("glassBlur", "glassAdaptive", "sheenEnabled"):
            if isinstance(obj.get(key), bool):
                out[key] = obj[key]
        if obj.get("motionProfile") in ("calm", "standard", "expressive", "reduced"):
            out["motionProfile"] = obj["motionProfile"]
        speed = obj.get("motionSpeed")
        # Match the live QML loader: malformed/out-of-range saved speed is
        # restored to the old default, not silently turned into an extreme.
        if (not isinstance(speed, bool) and isinstance(speed, (int, float))
                and 0.5 <= speed <= 2.0):
            out["motionSpeed"] = float(speed)
    elif name == "font-config.json":
        out["configVersion"] = 1
        family = obj.get("family")
        if family in ("JetBrainsMono Nerd Font", "FiraCode Nerd Font", "Hack Nerd Font",
                      "CaskaydiaCove Nerd Font", "SauceCodePro Nerd Font", "MesloLGS Nerd Font"):
            out["family"] = family
        out["scale"] = number(obj.get("scale"), 0.8, 1.5) or 1.0
    elif name == "matugen-colors.json":
        for key in set(defaults) | {"pink", "teal", "sky", "sourceColor",
                                    "materialBorder", "materialPrimaryContainer",
                                    "materialOnPrimaryContainer", "materialOnPrimary"}:
            value = obj.get(key)
            if isinstance(value, str) and re.fullmatch(r"#[a-fA-F0-9]{6}(?:[a-fA-F0-9]{2})?", value):
                out[key] = value
    elif name == "widget-config.json":
        out["configVersion"] = 7
        positions = ("top-left", "top-right", "bottom-left", "bottom-right")
        # Старая совмещённая схема виджетов (enabled/variant/position/...).
        if "enabled" in obj:
            out["clocksEnabled"] = obj["enabled"] is True
            out["statsEnabled"] = obj["enabled"] is True
        if obj.get("variant") == "clocks":
            out["statsEnabled"] = False
        elif obj.get("variant") == "stats":
            out["clocksEnabled"] = False
            if obj.get("position") in positions:
                out["statsPosition"] = obj["position"]
        if "showSeconds" in obj:
            out["clockShowSeconds"] = obj["showSeconds"] is True
        if obj.get("position") in positions:
            out["clockPosition"] = obj["position"]
        if obj.get("orientation") in ("row", "column"):
            out["statsOrientation"] = obj["orientation"]

        # Новые ключи имеют приоритет над миграцией.
        for key in ("clocksEnabled", "clockShowSeconds", "statsEnabled", "gridVisible", "gridSnap"):
            if isinstance(obj.get(key), bool):
                out[key] = obj[key]
        size = obj.get("gridSize")
        if type(size) in (int, float) and size in (16, 24, 32, 48, 64):
            out["gridSize"] = int(size)
        if obj.get("clockStyle") in ("digital", "analog", "minimal"):
            out["clockStyle"] = obj["clockStyle"]
        if obj.get("statsMode") in ("rings", "graph", "minimal"):
            out["statsMode"] = obj["statsMode"]
        if obj.get("statsOrientation") in ("row", "column"):
            out["statsOrientation"] = obj["statsOrientation"]
        if obj.get("clockPosition") in positions + ("custom",):
            out["clockPosition"] = obj["clockPosition"]
        if obj.get("statsPosition") in positions + ("custom",):
            out["statsPosition"] = obj["statsPosition"]
        for key in ("clockX", "clockY", "statsX", "statsY"):
            if key in obj:
                v = number(obj.get(key), 0.0, 1.0)
                if v is not None:
                    out[key] = v
        for key in ("clockScale", "statsScale"):
            if key in obj:
                v = number(obj.get(key), 0.7, 1.8)
                if v is not None:
                    out[key] = v
    elif name == "dock-config.json":
        out["configVersion"] = 1
        if type(obj.get("magnification")) is bool:
            out["magnification"] = obj["magnification"]
        for key, low, high in (("zoomPercent", 10, 100), ("zoomRadius", 2, 5), ("zoomSpeed", 50, 200)):
            if type(obj.get(key)) is int:
                out[key] = max(low, min(high, obj[key]))
        if isinstance(obj.get("enabled"), bool):
            out["enabled"] = obj["enabled"]
        if "iconSize" in obj and not isinstance(obj.get("iconSize"), bool):
            try:
                n = int(float(obj.get("iconSize")))
                out["iconSize"] = max(24, min(56, n))
            except Exception:
                pass
        if obj.get("position") in ("bottom", "left", "right", "top"):
            out["position"] = obj["position"]
        if isinstance(obj.get("pinnedApps"), list):
            pins = []
            for item in obj["pinnedApps"]:
                if not isinstance(item, str):
                    continue
                key = item.strip().lower()
                if key == "":
                    continue
                if not key.endswith(".desktop"):
                    key += ".desktop"
                if key not in pins:
                    pins.append(key)
            out["pinnedApps"] = pins
    elif name == "bar-config.json":
        out["configVersion"] = BAR_CONFIG_VERSION
        out["enabled"] = obj.get("enabled") is not False
        out["workspaceStyle"] = obj.get("workspaceStyle") if obj.get("workspaceStyle") in ("pills", "beads", "tabs") else "pills"
        if obj.get("style") in ("islands", "dynamic", "monolithic", "full"):
            out["style"] = obj["style"]
        if obj.get("position") in ("top", "bottom", "left", "right"):
            out["position"] = obj["position"]
        if isinstance(obj.get("compact"), bool):
            out["compact"] = obj["compact"]
        order = obj.get("moduleOrder")
        if isinstance(order, dict):
            merged = out.get("moduleOrder") if isinstance(out.get("moduleOrder"), dict) else {}
            merged = copy.deepcopy(merged)
            for section in ("left", "center", "right"):
                val = order.get(section)
                if isinstance(val, list):
                    merged[section] = list(dict.fromkeys(m for m in val if isinstance(m, str) and m in MODULES))
            # Match BarConfig.applyConfigText: migrate legacy layouts once, but
            # never add deliberately absent modules back into a modern profile.
            try:
                version = int(obj.get("configVersion", 1))
            except (TypeError, ValueError, OverflowError):
                version = 1
            left, right = merged.get("left"), merged.get("right")
            present = {m for section in ("left", "center", "right") for m in merged.get(section, [])}
            if version < 3 and isinstance(left, list) and "window" not in present:
                pos = left.index("workspaces") + 1 if "workspaces" in left else (left.index("mpris") if "mpris" in left else 0)
                left.insert(pos, "window")
            if version < 4 and isinstance(right, list) and "updates" not in present:
                pos = right.index("sysmon") + 1 if "sysmon" in right else len(right)
                right.insert(pos, "updates")
            out["moduleOrder"] = merged
        hidden = obj.get("hiddenModules")
        if isinstance(hidden, list):
            out["hiddenModules"] = [m for m in hidden if isinstance(m, str) and m in MODULES]
    elif name == "color-presets.json":
        old_id = obj.get("active", "wallpaper")
        aliases = {"catppuccin-mocha": "catppuccin", "catppuccin-latte": "catppuccin",
                   "rose-pine-dawn": "rose-pine", "gruvbox-light": "gruvbox",
                   "solarized-dark": "solarized", "solarized-light": "solarized",
                   "nord-light": "nord", "peach-light": "peach"}
        light_ids = {"catppuccin-latte", "rose-pine-dawn", "gruvbox-light",
                     "solarized-light", "nord-light", "peach-light"}
        families = {"wallpaper", "stone-trio", "catppuccin", "nord", "kanagawa", "gruvbox",
                    "rose-pine", "dracula", "tokyo-night", "everforest", "solarized",
                    "peach", "red", "mono"}
        active = aliases.get(old_id, old_id) if isinstance(old_id, str) else "wallpaper"
        out["active"] = active if active in families else "wallpaper"
        mode = obj.get("colorMode")
        if mode not in ("light", "dark"):
            mode = "light" if isinstance(old_id, str) and old_id in light_ids else (
                obj.get("wallpaperMode", "dark") if out["active"] == "wallpaper" else "dark")
        out["colorMode"] = mode if mode in ("light", "dark") else "dark"
        out["wallpaperMode"] = out["colorMode"]
    elif name == "screenshot-config.json":
        out["configVersion"] = 1

        def valid_dir(value):
            if not isinstance(value, str):
                return False
            value = value.strip()
            if value == "" or any(ch in value for ch in "\r\n\0"):
                return False
            return value.startswith("/") or value == "~" or value.startswith("~/")

        for key, fallback in (
            ("directory", "~/Pictures/Screenshots"),
            ("recordingDirectory", "~/Videos/Screenrecords"),
        ):
            value = obj.get(key)
            if valid_dir(value):
                value = value.strip()
                while len(value) > 1 and value.endswith("/") and value != "~":
                    value = value[:-1]
                out[key] = value
            else:
                out[key] = fallback
        if isinstance(obj.get("showNotification"), bool):
            out["showNotification"] = obj["showNotification"]
    elif name == "profile-rules.json":
        out["version"] = 1
        values = obj.get("hiddenDockApps", [])
        out["hiddenDockApps"] = list(dict.fromkeys(
            v.strip() for v in values
            if isinstance(v, str) and 0 < len(v.strip()) <= 200 and not re.search(r"[\x00-\x1f\x7f]", v)
        ))[:32] if isinstance(values, list) else []
    elif name == "notification-config.json":
        out["configVersion"] = 3
        out["focusRules"] = sanitize_focus_rules(obj.get("focusRules"))
        muted = obj.get("mutedApps")
        if isinstance(muted, list):
            out["mutedApps"] = list(dict.fromkeys(
                app for app in muted if isinstance(app, str) and app.strip()
            ))
        for key in ("manualDnd", "scheduleEnabled", "allowUrgent"):
            if isinstance(obj.get(key), bool):
                out[key] = obj[key]
        time_re = re.compile(r"^([01][0-9]|2[0-3]):[0-5][0-9]$")
        start = out.get("scheduleStart", "22:00")
        end = out.get("scheduleEnd", "08:00")
        if isinstance(obj.get("scheduleStart"), str) and time_re.match(obj["scheduleStart"]):
            start = obj["scheduleStart"]
        if isinstance(obj.get("scheduleEnd"), str) and time_re.match(obj["scheduleEnd"]):
            end = obj["scheduleEnd"]
        if start == end:
            start, end = "22:00", "08:00"
        out["scheduleStart"] = start
        out["scheduleEnd"] = end
    return out


def downloads_dir():
    home = os.path.expanduser("~")
    env = os.environ.get("XDG_DOWNLOAD_DIR") or ""
    if not env:
        config_root = os.environ.get("XDG_CONFIG_HOME") or ""
        if not os.path.isabs(config_root):
            config_root = os.path.join(home, ".config")
        cfg = os.path.join(config_root, "user-dirs.dirs")
        try:
            with open(cfg, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if line.startswith("XDG_DOWNLOAD_DIR="):
                        val = line.split("=", 1)[1].strip().strip('"')
                        env = os.path.expandvars(val.replace("$HOME", home))
                        break
        except OSError:
            pass
    if env:
        env = os.path.expanduser(env)
        if os.path.isdir(env):
            return env
    for cand in ("Загрузки", "Downloads"):
        p = os.path.join(home, cand)
        if os.path.isdir(p):
            return p
    return home


def build_payload(config_dir, repo_dir, theme_only=False):
    files = {}
    for name in (THEME_FILES if theme_only else FILES):
        cur = os.path.join(config_dir, name)
        obj = None
        try:
            obj = read_json(cur)
            if not isinstance(obj, dict):
                obj = None
        except Exception:
            obj = None
        if obj is None:
            obj = load_defaults(repo_dir, name)
        files[name] = sanitize(name, obj, load_defaults(repo_dir, name)) if theme_only else obj
    return {
        "app": APP_ID,
        "version": 1,
        "exportedAt": time.strftime("%Y-%m-%dT%H:%M:%S"),
        "files": files,
    }


def cmd_export(config_dir, repo_dir, theme_only=False):
    payload = build_payload(config_dir, repo_dir, theme_only)
    prefix = "fenestra-theme-" if theme_only else "fenestra-backup-"
    try:
        out_dir = downloads_dir()
        os.makedirs(out_dir, exist_ok=True)
        stamp = time.strftime("%Y%m%d-%H%M%S")
        path = os.path.join(out_dir, prefix + stamp + ".json")
        n = 2
        while os.path.exists(path):
            path = os.path.join(out_dir, prefix + stamp + "-" + str(n) + ".json")
            n += 1
        with open(path, "w", encoding="utf-8") as f:
            json.dump(payload, f, ensure_ascii=False, indent=2)
            f.write("\n")
    except OSError:
        sys.exit(6)
    print(path)


def cmd_import(backup, config_dir, repo_dir, theme_only=False):
    path = os.path.expandvars(os.path.expanduser((backup or "").strip()))
    if not path or not os.path.isfile(path):
        sys.exit(2)
    try:
        data = read_json(path)
    except Exception:
        sys.exit(3)
    if not isinstance(data, dict) or data.get("app") not in (APP_ID,) + LEGACY_APP_IDS or not isinstance(data.get("files"), dict):
        sys.exit(4)
    files = data["files"]
    known = [name for name in (THEME_FILES if theme_only else FILES) if name in files]
    if not known:
        sys.exit(4)
    prepared = {}
    for name in known:
        obj = files[name]
        if not isinstance(obj, dict):
            sys.exit(4)
        try:
            prepared[name] = sanitize(name, obj, load_defaults(repo_dir, name))
        except (ValueError, OverflowError):
            sys.exit(4)
    write_settings(config_dir, prepared)


def write_settings(config_dir, prepared):
    """Prepare all files before replacing any. Keep the prior bytes for recovery."""
    root = Path(config_dir)
    try:
        root.mkdir(parents=True, exist_ok=True)
        with (root / ".settings.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            recovery = Path(tempfile.mkdtemp(prefix=".before-import-", dir=root))
            with tempfile.TemporaryDirectory(dir=root) as staging:
                pending = Path(staging)
                for name, obj in prepared.items():
                    target = root / name
                    if target.is_symlink():
                        raise OSError("settings file is a symlink")
                    if target.exists():
                        shutil.copy2(target, recovery / name)
                    (pending / name).write_text(json.dumps(obj, ensure_ascii=False) + "\n",
                                                encoding="utf-8")
                    (pending / name).chmod(0o600)
                changed = []
                try:
                    for name in prepared:
                        os.replace(pending / name, root / name)
                        changed.append(name)
                except OSError:
                    for name in reversed(changed):
                        old = recovery / name
                        if old.exists():
                            os.replace(old, root / name)
                        else:
                            (root / name).unlink(missing_ok=True)
                    raise
    except OSError:
        sys.exit(5)


def cmd_reset(config_dir, repo_dir):
    try:
        prepared = {name: read_json(os.path.join(repo_dir, default_name(name))) for name in FILES}
    except (OSError, ValueError):
        sys.exit(5)
    write_settings(config_dir, prepared)


def main():
    args = sys.argv
    if len(args) < 4:
        sys.exit(1)
    mode = args[1]
    if mode in ("export", "export-theme"):
        cmd_export(args[2], args[3], mode == "export-theme")
    elif mode in ("import", "import-theme"):
        if len(args) < 5:
            sys.exit(1)
        cmd_import(args[2], args[3], args[4], mode == "import-theme")
    elif mode == "reset":
        cmd_reset(args[2], args[3])
    else:
        sys.exit(1)


if __name__ == "__main__":
    main()
