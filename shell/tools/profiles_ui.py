"""Local JSON bridge for Control Center. Never execute a command from a file or a label."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import stat
import tempfile
import uuid

if __package__:
    from . import profile, session
else:
    import profile
    import session

MAX_FILE = 2 * 1024 * 1024
MAX_ITEMS = 256
RULES = "profile-rules.json"


class Problem(Exception):
    """Stable error code, translated by the frontend."""


def parse_file(path):
    # A FIFO/device, partial file, or symlink is not an importable profile.
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as stream:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise Problem("format")
        raw = stream.read(MAX_FILE + 1)
        if len(raw) > MAX_FILE:
            raise Problem("size")
        return json.loads(raw.decode("utf-8"))


def write_json(path, value, replace=False):
    """Publish a complete mode-0600 file; a name collision never overwrites a save."""
    parent = path.parent
    parent.mkdir(parents=True, mode=0o700, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".studio-", dir=parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(value, stream, ensure_ascii=False, indent=2, allow_nan=False)
            stream.write("\n")
            if stream.tell() > MAX_FILE:
                raise Problem("size")
        if replace:
            os.replace(tmp, path)
        else:
            os.link(tmp, path)
    finally:
        Path(tmp).unlink(missing_ok=True)


def directory(kind, cfg):
    if kind == "profile":
        return cfg / "profiles"  # compatible with tools/profile.py
    if kind == "session":
        state = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
        return Path(state) / "fenestra" / "sessions"
    raise Problem("kind")


def path_for(kind, cfg, name):
    if not profile.valid_name(name):
        raise Problem("name")
    return directory(kind, cfg) / (name + ".json")


def entries(kind, cfg):
    folder = directory(kind, cfg)
    if not folder.exists():
        return []
    return sorted(p.stem for p in folder.iterdir() if p.suffix == ".json"
                  and not p.is_symlink() and p.is_file() and profile.valid_name(p.stem))


def fresh_name(kind, cfg, name):
    path = path_for(kind, cfg, name)
    if path.exists() or path.is_symlink():
        raise Problem("exists")
    if len(entries(kind, cfg)) >= MAX_ITEMS:
        raise Problem("full")
    return path


def normalize_profile(data, repo):
    sb = profile.sb
    if (not isinstance(data, dict) or data.get("app") not in (sb.APP_ID,) + sb.LEGACY_APP_IDS
            or not isinstance(data.get("files"), dict) or data.get("version", 1) != 1):
        raise Problem("format")
    source = data["files"]
    known = {}
    for key in sb.FILES:
        if key in source:
            if not isinstance(source[key], dict):
                raise Problem("format")
            known[key] = sb.sanitize(key, source[key], sb.load_defaults(repo, key))
    if not known:
        raise Problem("format")
    return {"app": sb.APP_ID, "version": 1, "files": known}


def normalize_session(data):
    def ident(value):
        return type(value) is int and 0 <= value < 2 ** 64

    def label(value):
        return isinstance(value, str) and 0 < len(value) <= 512 and value.isprintable()

    def records(key, fields):
        source = data.get(key)
        if not isinstance(source, list) or len(source) > 2048:
            raise Problem("format")
        seen, result = set(), []
        for record in source:
            if not isinstance(record, dict) or not ident(record.get("id")) or record["id"] in seen:
                raise Problem("format")
            seen.add(record["id"])
            if record.get("name") is not None and not label(record["name"]):
                raise Problem("format")
            if key == "windows" and (not label(record.get("app"))
                    or not ident(record.get("workspace"))
                    or (record.get("pid") is not None and not ident(record["pid"]))):
                raise Problem("format")
            result.append({k: record.get(k) for k in fields})
        return result

    if not isinstance(data, dict) or data.get("version") != 1:
        raise Problem("format")
    instance = data.get("instance")
    if not isinstance(instance, list) or len(instance) != 2 or not label(instance[0]) or not ident(instance[1]):
        raise Problem("format")
    return dict(version=1, instance=instance, spaces=records("spaces", ("id", "name")),
                windows=records("windows", ("id", "app", "pid", "workspace", "name")))


def capture_profile(cfg, repo):
    """Do not silently turn a damaged config or a link into an apparently good backup."""
    files = {}
    for key in profile.sb.FILES:
        try:
            value = parse_file(cfg / key)
        except FileNotFoundError:
            value = profile.sb.load_defaults(repo, key)
        if not isinstance(value, dict):
            raise Problem("format")
        files[key] = value
    return {"app": profile.sb.APP_ID, "version": 1, "files": files}


def normalize(kind, data, repo):
    return normalize_profile(data, repo) if kind == "profile" else normalize_session(data)


def current_session():
    if not os.environ.get("NIRI_SOCKET"):
        raise Problem("niri")
    try:
        return normalize_session(session.snapshot())
    except (OSError, KeyError, RuntimeError) as exc:
        raise Problem("niri") from exc


def token(value):
    canonical = json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=True)
    return hashlib.sha256(canonical.encode()).hexdigest()


def profile_plan(kind, cfg, repo, name):
    if kind == "preset":
        changes = profile.PRESETS.get(name)
        if changes is None:
            raise Problem("name")
    else:
        changes = normalize_profile(parse_file(path_for(kind, cfg, name)), repo)["files"]
    files, before = {}, {}
    for key, values in changes.items():
        path = cfg / key
        try:
            old = parse_file(path)
            if not isinstance(old, dict):
                raise Problem("format")
            exists = True
        except FileNotFoundError:
            old, exists = profile.sb.load_defaults(repo, key), False
        # A partial preset must preserve every unrelated key, including newer ones.
        new = dict(old, **values)
        if new != old:
            files[key] = new
            before[key] = old if exists else None
    return files, before


def session_plan(current, saved):
    windows = {w["id"]: w for w in current["windows"]}
    names = {s["id"]: s["name"] for s in current["spaces"]}
    rows = []
    for wid, dest in sorted(session.plan(saved, current)):
        live = windows[wid]
        rows.append(dict(id=wid, app=live["app"], pid=live["pid"], source=live["workspace"],
                         sourceName=names.get(live["workspace"]), dest=dest, destName=names.get(dest)))
    return rows


def valid_app(app):
    return isinstance(app, str) and 0 < len(app) <= 200 and app == app.strip() and app.isprintable()


def rules(cfg):
    try:
        data = parse_file(cfg / RULES)
    except FileNotFoundError:
        return []
    if not isinstance(data, dict) or data.get("version") != 1 or not isinstance(data.get("hiddenDockApps"), list):
        raise Problem("rules")
    apps = data["hiddenDockApps"]
    if len(apps) > 32 or not all(valid_app(app) for app in apps):
        raise Problem("rules")
    return sorted(set(apps))


def run(action, kind="profile", name="", arg="", cfg=None, repo=None):
    cfg = Path(cfg if cfg is not None else profile.default_config_dir())
    repo = repo if repo is not None else profile.repo_dir()
    if action == "list":
        try:
            apps, bad_rules = rules(cfg), False
        except (Problem, OSError, ValueError):
            apps, bad_rules = [], True
        return dict(profiles=entries("profile", cfg)[:MAX_ITEMS], sessions=entries("session", cfg)[:MAX_ITEMS],
                    apps=apps, badRules=bad_rules)
    if action in ("rule-add", "rule-remove"):
        if not valid_app(name):
            raise Problem("app")
        apps = set(rules(cfg))
        if action == "rule-add":
            apps.add(name)
        else:
            apps.discard(name)
        if len(apps) > 32:
            raise Problem("full")
        write_json(cfg / RULES, dict(version=1, hiddenDockApps=sorted(apps)), replace=True)
        return {"apps": sorted(apps)}
    if action == "preview" or action == "apply":
        if kind == "session":
            saved = normalize_session(parse_file(path_for(kind, cfg, name)))
            current = current_session()
            moves = session_plan(current, saved)
            stamp = token([kind, name, current["instance"], moves])
            if action == "preview":
                return dict(token=stamp, moves=moves, count=len(moves))
            if stamp != arg:
                raise Problem("stale")
            if not moves:
                return dict(count=0)
            undo = "before-" + uuid.uuid4().hex[:12]
            write_json(fresh_name(kind, cfg, undo), current)
            done = 0
            for move in moves:
                try:
                    session.request({"Action": {"MoveWindowToWorkspace": {
                        "window_id": move["id"], "reference": {"Id": move["dest"]}, "focus": False}}})
                except (OSError, KeyError, RuntimeError, ValueError):
                    return dict(error="partial", count=done, recovery=undo)
                done += 1
            return dict(count=done, recovery=undo)
        files, before = profile_plan(kind, cfg, repo, name)
        stamp = token([kind, name, before, files])
        if action == "preview":
            return dict(token=stamp, files=sorted(files), count=len(files))
        if stamp != arg:
            raise Problem("stale")
        if not files:
            return dict(count=0)
        undo = "before-" + uuid.uuid4().hex[:12]
        # Only the changed settings groups are included, never arbitrary file paths.
        previous = {k: v if v is not None else profile.sb.load_defaults(repo, k) for k, v in before.items()}
        write_json(fresh_name("profile", cfg, undo), dict(app=profile.sb.APP_ID, version=1, files=previous))
        profile.sb.write_settings(cfg, files)
        return dict(count=len(files), recovery=undo)
    path = path_for(kind, cfg, name)
    if action in ("save", "import"):
        path = fresh_name(kind, cfg, name)
        if action == "import":
            source = Path(arg)
            if not source.is_absolute():
                raise Problem("format")
            data = normalize(kind, parse_file(source), repo)
        else:
            data = capture_profile(cfg, repo) if kind == "profile" else current_session()
        write_json(path, data)
        return {"name": name}
    if action == "export":
        data = normalize(kind, parse_file(path), repo)
        filename = f"fenestra-{kind}-{name}-{uuid.uuid4().hex[:8]}.json"
        output = Path(profile.sb.downloads_dir()) / filename
        write_json(output, data)
        return {"path": str(output)}
    if action == "delete":
        path.unlink()
        return {"name": name}
    raise Problem("action")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["list", "save", "import", "export", "preview", "apply",
                                          "delete", "rule-add", "rule-remove"])
    parser.add_argument("kind", nargs="?", choices=["profile", "session", "preset"], default="profile")
    parser.add_argument("name", nargs="?", default="")
    parser.add_argument("arg", nargs="?", default="")
    args = parser.parse_args()
    try:
        result = run(**vars(args))
    except Problem as exc:
        result = {"error": str(exc)}
    except FileExistsError:
        result = {"error": "exists"}
    except FileNotFoundError:
        result = {"error": "missing"}
    except (ValueError, KeyError, TypeError, RecursionError):
        result = {"error": "format"}
    except (OSError, SystemExit):
        result = {"error": "io"}
    print(json.dumps(result, ensure_ascii=True, allow_nan=False))


if __name__ == "__main__":
    main()
