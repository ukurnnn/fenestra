#!/usr/bin/env python3
"""Named settings profiles: save the current config, or apply a saved one.

Profiles live in <config>/profiles/<name>.json and use the same format as
settings backups, so validation and migration are shared with settings-backup.py.

Usage (from the config folder, or from the repo's shell/ folder):
    python3 tools/profile.py list
    python3 tools/profile.py save <name>
    python3 tools/profile.py apply <name>

The running shell watches its config files, so an applied profile should show
up without a restart. If it does not, restart Quickshell.
"""
import importlib.util
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
NAME_RE = re.compile(r"[a-z0-9][a-z0-9_-]{0,31}")


def _load_backup_module():
    spec = importlib.util.spec_from_file_location(
        "settings_backup", os.path.join(HERE, "settings-backup.py")
    )
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


sb = _load_backup_module()


def default_config_dir():
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return os.path.join(base, "quickshell")


def repo_dir():
    # tools/ sits next to the *.default.json files, so their parent is the config root.
    return os.path.dirname(HERE)


def profiles_dir(config_dir):
    return os.path.join(config_dir, "profiles")


def valid_name(name):
    return bool(NAME_RE.fullmatch(name or ""))


def profile_path(config_dir, name):
    if not valid_name(name):
        raise ValueError("invalid profile name: %r (use a-z, 0-9, '-', '_', up to 32 chars)" % (name,))
    return os.path.join(profiles_dir(config_dir), name + ".json")


def save(config_dir, repo, name):
    """Write the current config as profile `name`. Returns the file path."""
    path = profile_path(config_dir, name)
    payload = sb.build_payload(config_dir, repo)
    os.makedirs(profiles_dir(config_dir), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, indent=2)
        f.write("\n")
    os.replace(tmp, path)
    return path


def apply(config_dir, repo, name):
    """Apply profile `name` to the config folder. Raises FileNotFoundError if missing.

    Reuses settings-backup's import, so invalid values are clamped or reset and
    the write is validated. Exits through sb.cmd_import's error codes on bad files.
    """
    path = profile_path(config_dir, name)
    if not os.path.isfile(path):
        raise FileNotFoundError(path)
    sb.cmd_import(path, config_dir, repo)
    return path


def names(config_dir):
    d = profiles_dir(config_dir)
    if not os.path.isdir(d):
        return []
    return sorted(f[:-5] for f in os.listdir(d) if f.endswith(".json") and valid_name(f[:-5]))


def main(argv):
    if not argv:
        print(__doc__.strip())
        return 1
    cmd, rest = argv[0], argv[1:]
    cfg, repo = default_config_dir(), repo_dir()
    try:
        if cmd == "list":
            for n in names(cfg):
                print(n)
            return 0
        if cmd in ("save", "apply") and len(rest) == 1:
            if cmd == "save":
                print(save(cfg, repo, rest[0]))
            else:
                apply(cfg, repo, rest[0])
                print("applied " + rest[0])
            return 0
    except FileNotFoundError as e:
        print("profile not found: %s" % e, file=sys.stderr)
        return 2
    except ValueError as e:
        print(str(e), file=sys.stderr)
        return 2
    print(__doc__.strip(), file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
