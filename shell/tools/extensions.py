#!/usr/bin/env python3
"""Fenestra extension broker: bounded data in, fixed routes/widget descriptors out."""
from contextlib import contextmanager
import hashlib
from itertools import islice
import json
import os
from pathlib import Path
import re
import secrets
import stat
import sys
import unicodedata


CAPABILITY = "launcher.alias"
WIDGET_CAPABILITY = "widget.display"
WIDGET_PLACEMENTS = ("widgets", "desktop-left", "desktop-right")
WIDGET_ICONS = ("clock", "calendar", "cpu", "memory", "bell", "moon", "star", "info")
WIDGET_SOURCES = {
    "value": ("clock.time", "clock.date", "system.cpu", "system.memory"),
    "status": ("appearance.mode", "notifications.dnd"),
    "progress": ("system.cpu", "system.memory"),
}
# This is an allowlist, not a way to invoke setting actions or arbitrary IPC.
PAGES = frozenset("audio bar bluetooth colors display dock fonts general layoutstudio "
                  "network notifications power studio widgets".split())
ID = re.compile(r"[a-z][a-z0-9-]{0,20}(?:\.[a-z][a-z0-9-]{0,20}){0,2}\Z")
ALIAS = re.compile(r"[a-z][a-z0-9-]{0,23}\Z")
DIGEST = re.compile(r"[a-f0-9]{64}\Z")
MAX_FILES, MAX_ENTRIES, MAX_BYTES = 32, 128, 16 * 1024
DIR = os.O_DIRECTORY | os.O_CLOEXEC
FILE = os.O_RDONLY | os.O_CLOEXEC | os.O_NOFOLLOW | os.O_NONBLOCK


class Invalid(ValueError):
    """Fixed, localizable reason code; never propagate file contents to the UI."""


def parse_bytes(raw):
    def pairs(items):
        result = {}
        for key, value in items:
            if key in result:
                raise Invalid("json")
            result[key] = value
        return result

    def bad_constant(_):
        raise Invalid("json")

    try:
        return json.loads(raw.decode("utf-8"), object_pairs_hook=pairs, parse_constant=bad_constant)
    except (ValueError, RecursionError):
        raise Invalid("json") from None


def fields(obj, required, optional=()):
    if (type(obj) is not dict or not set(required) <= obj.keys()
            or not obj.keys() <= set(required) | set(optional)):
        raise Invalid("schema")


def text(value, limit):
    if (type(value) is not str or not 1 <= len(value) <= limit or value != value.strip()
            or not value.isprintable() or "<" in value or ">" in value):
        raise Invalid("text")
    return unicodedata.normalize("NFC", value)


def checked_widgets(items, ident):
    if type(items) is not list or not 1 <= len(items) <= 6:
        raise Invalid("widgets")
    widgets, seen = [], set()
    for item in items:
        fields(item, ("id", "kind", "label"), ("text", "source", "icon", "placement"))
        key, kind = item["id"], item["kind"]
        if not isinstance(key, str) or not ALIAS.fullmatch(key) or key in seen:
            raise Invalid("widgets")
        if not isinstance(kind, str) or kind not in ("text", "value", "status", "progress", "icon"):
            raise Invalid("widget-kind")
        arg = "text" if kind == "text" else "icon" if kind == "icon" else "source"
        fields(item, ("id", "kind", "label", arg), ("placement", "icon"))
        icon = item.get("icon", "")
        if "icon" in item and icon not in WIDGET_ICONS:
            raise Invalid("widget-icon")
        placement = item.get("placement", "widgets")
        if placement not in WIDGET_PLACEMENTS:
            raise Invalid("widget-placement")
        source = item.get("source", "")
        if kind in WIDGET_SOURCES and source not in WIDGET_SOURCES[kind]:
            raise Invalid("widget-source")
        widgets.append(dict(id=ident + "/" + key, kind=kind, label=text(item["label"], 48),
                            text=text(item["text"], 96) if kind == "text" else "",
                            icon=icon, source=source, placement=placement))
        seen.add(key)
    return widgets


def checked_aliases(items, ident, name):
    if type(items) is not list or not 1 <= len(items) <= 8:
        raise Invalid("aliases")
    aliases, used = [], set()
    for item in items:
        fields(item, ("id", "title", "page"), ("keywords",))
        key, page, words = item["id"], item["page"], item.get("keywords", [])
        if not isinstance(key, str) or not ALIAS.fullmatch(key) or key in used:
            raise Invalid("aliases")
        if not isinstance(page, str) or page not in PAGES:
            raise Invalid("page")
        if type(words) is not list or len(words) > 6:
            raise Invalid("aliases")
        keywords = [text(word, 32) for word in words]
        aliases.append(dict(id=ident + "/" + key, title=text(item["title"], 64),
                            keywords=keywords, page=page, extensionName=name))
        used.add(key)
    return aliases


def checked(manifest, filename, origin):
    fields(manifest, ("apiVersion", "id", "name", "capabilities"), ("description", "aliases", "widgets"))
    version = manifest["apiVersion"]
    if type(version) is not int or version not in (1, 2):
        raise Invalid("version")
    ident = manifest["id"]
    if not isinstance(ident, str) or not ID.fullmatch(ident) or filename != ident + ".json":
        raise Invalid("id")
    if ident.startswith("fenestra.") != (origin == "bundled"):
        raise Invalid("namespace")
    caps = manifest["capabilities"]
    if version == 1:
        if caps != [CAPABILITY]:
            raise Invalid("capability")
        if "widgets" in manifest or "aliases" not in manifest:
            raise Invalid("schema")
    else:
        if (type(caps) is not list or WIDGET_CAPABILITY not in caps or len(caps) > 2
                or any(c not in (CAPABILITY, WIDGET_CAPABILITY) for c in caps)
                or len(caps) != len(set(caps))):
            raise Invalid("capability")
        if "widgets" not in manifest or ("aliases" in manifest) != (CAPABILITY in caps):
            raise Invalid("schema")
    name = text(manifest["name"], 64)
    description = text(manifest["description"], 180) if "description" in manifest else ""
    return dict(id=ident, name=name, description=description, origin=origin, apiVersion=version,
                capabilities=caps, aliases=checked_aliases(manifest["aliases"], ident, name) if CAPABILITY in caps else [],
                widgets=checked_widgets(manifest["widgets"], ident) if WIDGET_CAPABILITY in caps else [],
                error="")


@contextmanager
def directory(base, parts=(), create=False):
    """Honor the user's XDG root; don't follow symlinks inside our namespace."""
    if create:
        base.mkdir(mode=0o700, parents=True, exist_ok=True)
    fd = os.open(base, DIR)
    try:
        for part in parts:
            if create:
                try:
                    os.mkdir(part, 0o700, dir_fd=fd)
                except FileExistsError:
                    pass
            child = os.open(part, DIR | os.O_NOFOLLOW, dir_fd=fd)
            os.close(fd)
            fd = child
        yield fd
    finally:
        os.close(fd)


def read_regular(folder, name, limit):
    # Refuse special files before opening; verify the opened descriptor as well.
    info = os.stat(name, dir_fd=folder, follow_symlinks=False)
    if not stat.S_ISREG(info.st_mode):
        raise Invalid("file")
    with os.fdopen(os.open(name, FILE, dir_fd=folder), "rb") as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_size > limit:
            raise Invalid("size")
        raw = stream.read(limit + 1)
        if len(raw) > limit:
            raise Invalid("size")
        return raw


def roots():
    def xdg(key, fallback):
        configured = os.environ.get(key, "")
        return Path(configured) if os.path.isabs(configured) else Path.home() / fallback
    return (Path(__file__).resolve().parents[1], xdg("XDG_CONFIG_HOME", ".config"),
            xdg("XDG_STATE_HOME", ".local/state"))


def discover(bundled, config):
    entries, warnings = [], []
    for origin, base, parts in (("bundled", bundled, ("examples", "extensions")),
                                ("user", config, ("fenestra", "extensions"))):
        try:
            with directory(base, parts) as folder:
                with os.scandir(folder) as listing:
                    names = [entry.name for entry in islice(listing, MAX_ENTRIES + 1)]
                manifests = sorted(name for name in names if name.endswith(".json"))
                if len(names) > MAX_ENTRIES or len(manifests) > MAX_FILES:
                    warnings.append("directory-limit")
                    continue
                for filename in manifests:
                    try:
                        raw = read_regular(folder, filename, MAX_BYTES)
                        item = checked(parse_bytes(raw), filename, origin)
                        item["digest"] = hashlib.sha256(raw).hexdigest()
                    except (Invalid, OSError) as exc:
                        # Don't display arbitrary path bytes, control chars or markup.
                        stem = filename[:-5]
                        item = dict(id="", name=filename if ID.fullmatch(stem) else "",
                                    origin=origin, capabilities=[], aliases=[], widgets=[], digest="",
                                    description="", error=str(exc) if isinstance(exc, Invalid) else "file")
                    entries.append(item)
        except FileNotFoundError:
            pass
        except OSError:
            warnings.append("directory")
    return entries, warnings


GRANTS = ("fenestra", "extension-grants-v1")


def apply_grants(entries, state):
    for item in entries:
        item["enabled"] = False
        item["changed"] = False
    try:
        with directory(state, GRANTS) as folder:
            for item in entries:
                if item["error"]:
                    continue
                try:
                    value = read_regular(folder, item["id"] + ".grant", 64).decode("ascii")
                    if not DIGEST.fullmatch(value):
                        raise Invalid("grant")
                    item["enabled"] = value == item["digest"]
                    item["changed"] = not item["enabled"]
                except FileNotFoundError:
                    pass
                except (Invalid, OSError, UnicodeError):
                    # An invalid grant never enables the extension. It can be
                    # replaced deliberately using the normal enable button.
                    item["changed"] = True
    except FileNotFoundError:
        pass
    except OSError:
        return ["state"]
    return []


def change(state, ident, digest):
    if not isinstance(ident, str) or not ID.fullmatch(ident):
        raise Invalid("id")
    if digest is not None and not DIGEST.fullmatch(digest):
        raise Invalid("changed")
    try:
        with directory(state, GRANTS, create=digest is not None) as folder:
            filename = ident + ".grant"
            if digest is None:
                os.unlink(filename, dir_fd=folder)
                os.fsync(folder)
                return
            # One private file per grant. Concurrent changes to different IDs
            # cannot overwrite one another. A crash before replace grants nothing.
            temp = ".new-" + secrets.token_hex(12)
            fd = os.open(temp, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_CLOEXEC, 0o600, dir_fd=folder)
            try:
                with os.fdopen(fd, "wb") as stream:
                    stream.write(digest.encode("ascii"))
                    stream.flush()
                    os.fsync(stream.fileno())
                os.replace(temp, filename, src_dir_fd=folder, dst_dir_fd=folder)
                os.fsync(folder)
            finally:
                try:
                    os.unlink(temp, dir_fd=folder)
                except FileNotFoundError:
                    pass
    except FileNotFoundError:
        if digest is not None:
            raise


def snapshot(paths, args):
    bundled, config, state = paths
    entries, warnings = discover(bundled, config)
    error = ""
    try:
        if len(args) == 3 and args[0] == "enable":
            ident, expected = args[1:]
            match = next((e for e in entries if e["id"] == ident and not e["error"]), None)
            if not match or expected != match["digest"]:
                raise Invalid("changed")
            change(state, ident, expected)
        elif len(args) == 2 and args[0] == "disable":
            change(state, args[1], None)
        elif args != ["list"]:
            raise Invalid("request")
    except Invalid as exc:
        error = str(exc)
    except OSError:
        error = "state"
    warnings += apply_grants(entries, state)
    return dict(apiVersion=1, entries=entries, warnings=warnings, error=error)


def main():
    if os.environ.get("FENESTRA_NO_EXTENSIONS") == "1":
        print(json.dumps(dict(apiVersion=1, entries=[], warnings=[], error="disabled")))
        return 0
    try:
        data = snapshot(roots(), sys.argv[1:] or ["list"])
    except (OSError, ValueError):
        data = dict(apiVersion=1, entries=[], warnings=[], error="broker")
    print(json.dumps(data, ensure_ascii=True, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
