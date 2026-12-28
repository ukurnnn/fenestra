#!/usr/bin/env python3
"""Opt-in Matugen app themes. No package installation, profile reads or app restarts."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import sys
import tempfile
from contextlib import contextmanager

HEX = re.compile(r"#[0-9a-fA-F]{6}\Z")
DIGEST = re.compile(r"[0-9a-f]{64}\Z")
LIMIT = 2 * 1024 * 1024
STATE = "fenestra/theme-sync/state.json"
LOCK = "fenestra/theme-sync/lock"

# All destinations are fixed, relative to XDG_CONFIG_HOME. Browser packages
# contain only public colors, never touch a browser's profile or preferences.
TARGETS = {
    "alacritty": {"name": "Alacritty", "bins": ("alacritty",), "desktop": ("Alacritty",),
                  "files": ("alacritty/fenestra.toml",)},
    "kitty": {"name": "Kitty", "bins": ("kitty",), "detect": ("kitty",),
              "files": ("kitty/fenestra-colors.conf",), "hook": "kitty/kitty.conf"},
    "gtk3": {"name": "GTK 3", "bins": ("gtk3-demo", "gtk-query-immodules-3.0"), "detect": ("gtk-3.0",),
             "library": "libgtk-3.so.0", "files": ("gtk-3.0/fenestra-colors.css",), "hook": "gtk-3.0/gtk.css"},
    "gtk4": {"name": "GTK 4", "bins": ("gtk4-demo", "gtk4-launch"), "detect": ("gtk-4.0",),
             "library": "libgtk-4.so.1", "files": ("gtk-4.0/fenestra-colors.css",), "hook": "gtk-4.0/gtk.css"},
    "neovim": {"name": "Neovim", "bins": ("nvim",), "detect": ("nvim",),
               "files": ("nvim/colors/fenestra.lua",)},
    "chromium": {"name": "Chromium / Chrome / Brave", "bins": ("chromium", "chromium-browser", "google-chrome", "google-chrome-stable", "brave", "brave-browser", "vivaldi"),
                 "desktop": ("org.chromium.Chromium", "com.google.Chrome", "com.brave.Browser", "com.vivaldi.Vivaldi"),
                 "files": ("fenestra/theme-sync/chromium/manifest.json",)},
    "firefox": {"name": "Firefox", "bins": ("firefox", "firefox-esr", "librewolf"),
                "desktop": ("org.mozilla.firefox", "io.gitlab.librewolf-community"),
                "files": ("fenestra/theme-sync/firefox/manifest.json",)},
}
ROLES = ("bg", "surface", "surface1", "overlay", "fg", "fgMuted", "accent",
         "accent2", "red", "green", "yellow", "orange", "mauve")


class Conflict(ValueError):
    pass


def digest(value):
    return hashlib.sha256(value).hexdigest()


def json_bytes(value):
    return (json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode("utf-8")


def root_path():
    configured = os.environ.get("XDG_CONFIG_HOME")
    return Path(configured) if configured and Path(configured).is_absolute() else Path.home() / ".config"


def checked_path(root, relative):
    """Refuse symlinks/special files, including ancestor directories. The
    configured XDG root itself may not be a symlink either."""
    if not root.is_absolute() or ".." in root.parts:
        raise Conflict("invalid config root")
    parts = Path(relative).parts
    if not parts or Path(relative).is_absolute() or ".." in parts:
        raise Conflict("invalid managed path")
    path = root.joinpath(*parts)
    for node in (*reversed(path.parents), path):
        try:
            info = node.lstat()
        except FileNotFoundError:
            continue
        if stat.S_ISLNK(info.st_mode):
            raise Conflict(f"symlink not managed: {node}")
        if node != path and not stat.S_ISDIR(info.st_mode):
            raise Conflict(f"not a directory: {node}")
        if node == path and (not stat.S_ISREG(info.st_mode) or info.st_nlink != 1):
            raise Conflict(f"not a private regular file: {node}")
    return path


def read(root, relative):
    path = checked_path(root, relative)
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        return None
    with os.fdopen(fd, "rb") as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
            raise Conflict(f"not a private regular file: {path}")
        data = stream.read(LIMIT + 1)
    if len(data) > LIMIT:
        raise Conflict(f"file too large: {path}")
    return data


def write(root, relative, old, new):
    if old == new:
        return
    path = checked_path(root, relative)
    if read(root, relative) != old:
        raise Conflict(f"changed during operation: {path}")
    if new is None:
        path.unlink()
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    checked_path(root, relative)
    mode = stat.S_IMODE(path.stat().st_mode) if old is not None else 0o600
    fd, name = tempfile.mkstemp(prefix=".fenestra-theme-", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            os.fchmod(stream.fileno(), mode)
            stream.write(new)
            stream.flush()
            os.fsync(stream.fileno())
        if read(root, relative) != old:
            raise Conflict(f"changed during operation: {path}")
        os.replace(name, path)
    finally:
        if os.path.exists(name):
            os.unlink(name)


@contextmanager
def lock(root):
    path = checked_path(root, LOCK)
    path.parent.mkdir(parents=True, exist_ok=True)
    fd = os.open(checked_path(root, LOCK), os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
            raise Conflict("invalid lock file")
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield
    except BlockingIOError as exc:
        raise Conflict("theme sync already running; retry") from exc
    finally:
        os.close(fd)


def read_state(root):
    raw = read(root, STATE)
    if raw is None:
        return {"version": 1, "targets": {}}, None
    state = json.loads(raw)
    if not isinstance(state, dict) or state.get("version") != 1 or not isinstance(state.get("targets"), dict):
        raise Conflict("invalid theme sync state")
    for target, entry in state["targets"].items():
        if target not in TARGETS or not isinstance(entry, dict) or not isinstance(entry.get("auto"), bool):
            raise Conflict("invalid managed target")
        hashes = entry.get("hashes")
        if not isinstance(hashes, dict) or set(hashes) != set(TARGETS[target]["files"]) or not all(isinstance(v, str) and DIGEST.fullmatch(v) for v in hashes.values()):
            raise Conflict("invalid managed file digest")
        if TARGETS[target].get("hook"):
            hook = entry.get("hook")
            if not isinstance(hook, dict) or not all(isinstance(hook.get(k), bool) for k in ("created", "separator")):
                raise Conflict("invalid managed include state")
    return state, raw


def palette(path):
    # Palette is produced by Fenestra; parse only six-digit colors. Unknown
    # fields are ignored: text, CSS, Lua and manifest content cannot be injected.
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as stream:
        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
            raise ValueError("palette must be a regular file")
        raw = stream.read(LIMIT + 1)
    if len(raw) > LIMIT:
        raise ValueError("palette too large")
    data = json.loads(raw)
    if not isinstance(data, dict):
        raise ValueError("invalid palette object")
    default = json.loads((Path(__file__).resolve().parents[1] / "matugen-colors.default.json").read_text())
    colors = {}
    for key in ROLES:
        value = data.get(key, default.get(key))
        if not isinstance(value, str) or not HEX.fullmatch(value) or (key in ("bg", "fg", "accent") and key not in data):
            raise ValueError(f"missing or invalid palette color: {key}")
        colors[key] = value.lower()
    return colors


def rgb(color):
    return [int(color[n:n + 2], 16) for n in (1, 3, 5)]


def luminance(color):
    def linear(channel):
        v = channel / 255
        return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4
    r, g, b = map(linear, rgb(color))
    return .2126 * r + .7152 * g + .0722 * b


def ink(preferred, background):
    a, b = sorted((luminance(preferred), luminance(background)))
    return preferred if (b + .05) / (a + .05) >= 4.5 else ("#000000" if luminance(background) > .179 else "#ffffff")


def blend(a, b, weight):
    return "#%02x%02x%02x" % tuple(round(x * (1 - weight) + y * weight) for x, y in zip(rgb(a), rgb(b)))


def render(target, colors):
    p = colors
    fg, mute, on_accent = ink(p["fg"], p["bg"]), ink(p["fgMuted"], p["bg"]), ink(p["bg"], p["accent"])
    if target == "alacritty":
        return (f'[colors.primary]\nbackground = "{p["bg"]}"\nforeground = "{fg}"\n'
                f'[colors.cursor]\ncursor = "{p["accent"]}"\ntext = "{on_accent}"\n'
                f'[colors.selection]\nbackground = "{p["accent"]}"\ntext = "{on_accent}"\n').encode()
    if target == "kitty":
        roles = {"foreground": fg, "background": p["bg"], "selection_foreground": on_accent,
                 "selection_background": p["accent"], "cursor": p["accent"], "cursor_text_color": on_accent,
                 "active_tab_foreground": on_accent, "active_tab_background": p["accent"],
                 "inactive_tab_foreground": ink(p["fg"], p["surface"]), "inactive_tab_background": p["surface"],
                 "active_border_color": p["accent"], "inactive_border_color": p["overlay"], "url_color": p["accent2"]}
        ansi = [p["surface1"], p["red"], p["green"], p["yellow"], p["accent"], p["mauve"], p["accent2"], fg]
        roles.update({f"color{i}": c for i, c in enumerate(ansi)})
        roles.update({f"color{i+8}": blend(c, fg, .22) for i, c in enumerate(ansi)})
        return ("# Fenestra generated colors\n" + "\n".join(f"{key} {value}" for key, value in roles.items()) + "\n").encode()
    if target.startswith("gtk"):
        role = {"theme_bg_color": p["bg"], "theme_fg_color": fg, "theme_base_color": p["surface"],
                "theme_text_color": ink(p["fg"], p["surface"]), "theme_selected_bg_color": p["accent"],
                "theme_selected_fg_color": on_accent, "theme_unfocused_bg_color": p["bg"], "theme_unfocused_fg_color": fg,
                "theme_unfocused_base_color": p["surface"], "theme_unfocused_text_color": ink(p["fg"], p["surface"]),
                "theme_unfocused_selected_bg_color": p["accent"], "theme_unfocused_selected_fg_color": on_accent,
                "borders": p["overlay"], "error_color": p["red"], "warning_color": p["yellow"], "success_color": p["green"],
                "accent_color": p["accent"], "accent_bg_color": p["accent"], "accent_fg_color": on_accent,
                "window_bg_color": p["bg"], "window_fg_color": fg, "view_bg_color": p["surface"],
                "view_fg_color": ink(p["fg"], p["surface"]), "headerbar_bg_color": p["surface1"],
                "headerbar_fg_color": ink(p["fg"], p["surface1"]), "card_bg_color": p["surface"],
                "card_fg_color": ink(p["fg"], p["surface"])}
        return ("/* Fenestra generated colors; apps may override these named colors. */\n" +
                "\n".join(f"@define-color {key} {value};" for key, value in role.items()) + "\n").encode()
    if target == "neovim":
        groups = {"Normal": {"fg": fg, "bg": p["bg"]}, "NormalFloat": {"fg": ink(p["fg"], p["surface"]), "bg": p["surface"]},
                  "FloatBorder": {"fg": p["accent"], "bg": p["surface"]}, "Comment": {"fg": mute, "italic": True},
                  "CursorLine": {"bg": p["surface"]}, "Visual": {"bg": p["accent"], "fg": on_accent},
                  "Search": {"bg": p["accent"], "fg": on_accent}, "IncSearch": {"bg": p["accent2"], "fg": ink(p["bg"], p["accent2"])},
                  "LineNr": {"fg": mute}, "CursorLineNr": {"fg": ink(p["accent"], p["surface"]), "bold": True},
                  "StatusLine": {"bg": p["surface1"], "fg": ink(p["fg"], p["surface1"])}, "StatusLineNC": {"bg": p["surface"], "fg": ink(p["fgMuted"], p["surface"])},
                  "Pmenu": {"bg": p["surface"], "fg": ink(p["fg"], p["surface"])}, "PmenuSel": {"bg": p["accent"], "fg": on_accent}}
        for names, key in [("String Character", "green"), ("Function Identifier", "accent"), ("Statement Keyword Conditional Repeat", "mauve"),
                           ("Number Boolean Constant", "orange"), ("Type Structure", "accent2"), ("DiagnosticError ErrorMsg", "red"),
                           ("DiagnosticWarn WarningMsg", "yellow"), ("DiagnosticInfo", "accent"), ("DiagnosticHint", "accent2")]:
            for name in names.split():
                groups[name] = {"fg": ink(p[key], p["bg"])}
        lines = ["-- Fenestra generated colors", "vim.g.colors_name = nil",
                 "vim.o.background = '%s'" % ("dark" if luminance(p["bg"]) < .179 else "light"),
                 "vim.cmd('highlight clear')", "if vim.fn.exists('syntax_on') == 1 then vim.cmd('syntax reset') end",
                 "vim.g.colors_name = 'fenestra'"]
        for name, attrs in groups.items():
            props = ", ".join(f"{k} = " + (str(v).lower() if isinstance(v, bool) else repr(v)) for k, v in attrs.items())
            lines.append(f"vim.api.nvim_set_hl(0, '{name}', {{ {props} }})")
        return ("\n".join(lines) + "\n").encode()
    if target == "chromium":
        theme = {"frame": p["bg"], "frame_inactive": p["surface"], "toolbar": p["surface1"], "tab_text": ink(p["fg"], p["surface1"]),
                 "tab_background_text": fg, "bookmark_text": ink(p["fg"], p["surface1"]), "ntp_background": p["bg"], "ntp_text": fg,
                 "ntp_link": ink(p["accent"], p["bg"]), "button_background": p["accent"], "omnibox_background": p["surface"], "omnibox_text": ink(p["fg"], p["surface"])}
        return json_bytes({"manifest_version": 3, "name": "Fenestra colors", "version": "1.0", "theme": {"colors": {k: rgb(v) for k, v in theme.items()}}})
    if target == "firefox":
        theme = {"frame": p["bg"], "tab_background_text": fg, "toolbar": p["surface1"], "toolbar_text": ink(p["fg"], p["surface1"]),
                 "toolbar_field": p["surface"], "toolbar_field_text": ink(p["fg"], p["surface"]), "toolbar_field_focus": p["surface"],
                 "toolbar_field_text_focus": ink(p["fg"], p["surface"]), "tab_line": p["accent"], "popup": p["surface"], "popup_text": ink(p["fg"], p["surface"]),
                 "ntp_background": p["bg"], "ntp_text": fg, "sidebar": p["surface"], "sidebar_text": ink(p["fg"], p["surface"])}
        return json_bytes({"manifest_version": 2, "name": "Fenestra colors", "version": "1.0", "theme": {"colors": theme},
                           "browser_specific_settings": {"gecko": {"id": "fenestra-colors@local.invalid"}}})
    raise ValueError("unknown app")


def hook_block(target, separator):
    if target == "kitty":
        return (b"\n" if separator else b"") + b"# BEGIN FENESTRA APP COLORS\ninclude fenestra-colors.conf\n# END FENESTRA APP COLORS\n"
    return b'/* BEGIN FENESTRA APP COLORS */\n@import url("fenestra-colors.css");\n/* END FENESTRA APP COLORS */\n'


def inspect_hook(root, target, entry):
    filename = TARGETS[target].get("hook")
    if not filename:
        return None, None, None
    old = read(root, filename)
    text = old or b""
    if entry is not None:
        metadata = entry["hook"]
        block = hook_block(target, metadata["separator"])
        if text.count(block) != 1 or text.count(b"BEGIN FENESTRA APP COLORS") != 1 or text.count(b"END FENESTRA APP COLORS") != 1:
            raise Conflict(f"managed include was edited or removed: {root / filename}")
        return old, metadata, block
    if b"FENESTRA APP COLORS" in text or (b"fenestra-colors.conf" if target == "kitty" else b"fenestra-colors.css") in text:
        raise Conflict(f"include already exists without ownership: {root / filename}")
    # GTK @import must appear before rules. Refuse non-UTF8 or BOM/charset
    # rather than changing the file's encoding or @charset position.
    try:
        text.decode("utf-8")
    except UnicodeError as exc:
        raise Conflict(f"unsupported config encoding: {root / filename}") from exc
    if target.startswith("gtk") and (text.startswith(b"\xef\xbb\xbf") or b"@charset" in text.lower()):
        raise Conflict(f"GTK CSS has explicit encoding: {root / filename}")
    separator = target == "kitty" and bool(text) and not text.endswith(b"\n")
    metadata = {"created": old is None, "separator": separator}
    return old, metadata, hook_block(target, separator)


def changes_for(root, target, entry, colors, automatic, rollback=False):
    spec = TARGETS[target]
    operations = []
    hashes = {}
    for filename in spec["files"]:
        old = read(root, filename)
        if entry is None and old is not None:
            raise Conflict(f"unmanaged file already exists: {root / filename}")
        if entry is not None and (old is None or digest(old) != entry["hashes"][filename]):
            raise Conflict(f"managed file was edited or removed: {root / filename}")
        new = None if rollback else render(target, colors)
        operations.append((filename, old, new))
        if new is not None:
            hashes[filename] = digest(new)
    metadata = {"auto": automatic, "hashes": hashes}
    if spec.get("hook"):
        old, hook, block = inspect_hook(root, target, entry)
        if rollback:
            # Original bytes, including missing final newline, survive; user
            # changes outside the marker are never replaced with an old backup.
            before, after = old.split(block, 1)
            new = before + (b"\n" if hook["separator"] and after else b"") + after
            if hook["created"] and not new:
                new = None
            operations.insert(0, (spec["hook"], old, new))
        else:
            if entry is None:
                if old is not None:
                    # Keep one private copy per distinct original, even after rollback.
                    backup = f"fenestra/theme-sync/backups/{target}/{digest(old)}.bak"
                    previous = read(root, backup)
                    if previous is not None and previous != old:
                        raise Conflict(f"modified backup: {root / backup}")
                    operations.insert(0, (backup, previous, old))
                new = (old or b"") + block if target == "kitty" else block + (old or b"")
                if len(new) > LIMIT:
                    raise Conflict("include would exceed safe rollback size")
                operations.append((spec["hook"], old, new))
            metadata["hook"] = hook
    return operations, metadata


def commit(root, operations):
    done = []
    try:
        for filename, old, new in operations:
            write(root, filename, old, new)
            if old != new:
                done.append((filename, old, new))
    except (OSError, ValueError):
        for filename, old, new in reversed(done):
            try:
                write(root, filename, new, old)
            except (OSError, ValueError):
                # Preserve a concurrent edit. The original conflict is reported.
                pass
        raise


def detected(root, spec):
    if any(shutil.which(x) for x in spec.get("bins", ())):
        return True
    if spec.get("library") and any((Path(lib) / spec["library"]).exists() for lib in ("/usr/lib", "/usr/lib64", "/usr/lib/x86_64-linux-gnu", "/usr/lib/aarch64-linux-gnu")):
        return True
    data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    dirs = (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
    desktop_dirs = (data / "applications", data / "flatpak/exports/share/applications",
                    Path("/var/lib/flatpak/exports/share/applications"),
                    *(Path(d) / "applications" for d in dirs if d.startswith("/")))
    return any((path / (name + ".desktop")).is_file() for name in spec.get("desktop", ()) for path in desktop_dirs)


def target_conflict(root, target, entry):
    try:
        spec = TARGETS[target]
        for path in spec["files"]:
            raw = read(root, path)
            if entry is None and raw is not None:
                raise Conflict(f"unmanaged file already exists: {root / path}")
            if entry is not None and (raw is None or digest(raw) != entry["hashes"][path]):
                raise Conflict(f"managed file was edited or removed: {root / path}")
        inspect_hook(root, target, entry)
        return ""
    except (OSError, ValueError) as exc:
        return str(exc)


def list_targets(root, state):
    return [{"id": target, "name": spec["name"], "detected": detected(root, spec), "managed": target in state["targets"],
             "configured": any((root / x).is_dir() for x in spec.get("detect", ())),
             "auto": state["targets"].get(target, {}).get("auto", False), "paths": [str(root / name) for name in (*spec["files"], *((spec["hook"],) if spec.get("hook") else ()))],
             "manual": not bool(spec.get("hook")), "conflict": target_conflict(root, target, state["targets"].get(target))} for target, spec in TARGETS.items()]


def execute(args):
    root = root_path()
    if args.action == "list":
        state, _ = read_state(root)
        return {"targets": list_targets(root, state)}
    if args.action == "preview":
        state, _ = read_state(root)
        colors = palette(args.palette or root / "quickshell/matugen-colors.json")
        entry = state["targets"].get(args.target)
        ops, _ = changes_for(root, args.target, entry, colors, args.auto)
        return {"target": args.target, "operations": [{"path": str(root / path), "change": "unchanged" if old == new else "create" if old is None else "managed update"} for path, old, new in ops], "palette": colors, "paletteDigest": digest(json_bytes(colors))}
    # Auto is a no-op on a fresh install and does not create a lock/state dir.
    if args.action == "auto":
        state, _ = read_state(root)
        if not any(x["auto"] for x in state["targets"].values()):
            return {"updated": [], "errors": {}}
    with lock(root):
        state, raw = read_state(root)
        colors = None if args.action == "rollback" else palette(args.palette or root / "quickshell/matugen-colors.json")
        if args.expect and (args.action != "apply" or digest(json_bytes(colors)) != args.expect):
            raise Conflict("palette changed after preview; preview again")
        if args.action == "auto":
            targets = [target for target, entry in state["targets"].items() if entry["auto"]]
        else:
            targets = [args.target]
        updated, errors = [], {}
        for target in targets:
            entry = state["targets"].get(target)
            if args.action == "rollback" and entry is None:
                raise Conflict("app has no managed theme")
            try:
                ops, new_entry = changes_for(root, target, entry, colors, args.action == "auto" or args.auto, args.action == "rollback")
                next_state = {"version": 1, "targets": dict(state["targets"])}
                if args.action == "rollback":
                    del next_state["targets"][target]
                else:
                    next_state["targets"][target] = new_entry
                new_raw = json_bytes(next_state)
                commit(root, [*ops, (STATE, raw, new_raw)])
                state, raw = next_state, new_raw
                updated.append(target)
            except (OSError, ValueError) as exc:
                if args.action != "auto":
                    raise
                errors[target] = str(exc)
        return {"updated": updated, "errors": errors, "targets": list_targets(root, state)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("list", "preview", "apply", "auto", "rollback"))
    parser.add_argument("target", nargs="?", choices=TARGETS)
    parser.add_argument("--palette", type=Path)
    parser.add_argument("--expect", help="Require the palette digest shown by preview before applying")
    parser.add_argument("--auto", action="store_true", help="Continue syncing generated files with future committed palettes")
    args = parser.parse_args()
    if (args.action in ("preview", "apply", "rollback")) != bool(args.target):
        parser.error("preview/apply/rollback require a target; list/auto do not")
    try:
        result = execute(args)
        print(json.dumps(result, ensure_ascii=False))
        return 2 if result.get("errors") else 0
    except (OSError, ValueError, TypeError, KeyError) as exc:
        print(json.dumps({"error": str(exc)}, ensure_ascii=False))
        return 2


if __name__ == "__main__":
    sys.exit(main())
