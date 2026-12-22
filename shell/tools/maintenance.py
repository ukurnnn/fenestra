"""Diagnose, preview in isolation or exchange a Fenestra installation on Linux."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

SOURCE = Path(__file__).resolve().parents[1]


def runtime_file(path):
    return (path.suffix == ".json" and not path.name.endswith(".default.json")
            or path.name in {"profiles", ".last-wallpaper-path"})


def stage(dest, previous=None):
    def ignore(directory, names):
        return [name for name in names if name in {"__pycache__", ".settings.lock"} or name.startswith(".before-import-")
                or (Path(directory) == SOURCE and runtime_file(Path(name)))]
    shutil.copytree(SOURCE, dest, ignore=ignore)
    subprocess.run([sys.executable, "-B", SOURCE / "tools/shell_updates.py",
                    "--stamp-copy", dest], check=True)
    if previous:
        for path in previous.iterdir():
            if not runtime_file(path):
                continue
            if path.is_dir():
                shutil.copytree(path, dest / path.name, symlinks=True)
            elif path.is_file():
                shutil.copy2(path, dest / path.name)


def exchange(target, backup):
    # Both names remain usable even if the process is interrupted.
    subprocess.run(["mv", "--exchange", "--no-copy", "-T", "--", backup, target], check=True)


def update(target):
    if target.resolve() == SOURCE:
        raise ValueError("Use a separate checkout as the update source")
    if target.resolve().is_relative_to(SOURCE) or SOURCE.is_relative_to(target.resolve()):
        raise ValueError("Source and destination must be separate trees")
    if not (target / "shell.qml").is_file() or not (target / "BarConfig.qml").is_file():
        raise ValueError("Expected an existing Fenestra installation")
    slot = Path(tempfile.mkdtemp(prefix="fenestra-recovery-", dir=target.parent))
    backup = slot / "quickshell"
    stage(backup, target)
    exchange(target, backup)
    return slot.name


def rollback(target, name):
    if not name.startswith("fenestra-recovery-") or Path(name).name != name:
        raise ValueError("Expected a recovery directory name")
    backup = target.parent / name / "quickshell"
    if not (backup / "shell.qml").is_file():
        raise ValueError("Missing recovery copy")
    exchange(target, backup)


def doctor(target):
    ok = True
    for tool in ("qs", "niri", "qmllint", "cliphist", "wl-copy", "wpctl", "grim", "slurp",
                 "wf-recorder", "wl-screenrec", "cava"):
        print(tool, shutil.which(tool) or "missing")
        if tool == "qs" and not shutil.which(tool):
            ok = False
    for path in sorted(target.glob("*.json")):
        try:
            json.loads(path.read_text())
        except (ValueError, OSError) as exc:
            print(path.name, exc)
            ok = False
    if not (target / "shell.qml").is_file():
        print("Missing shell.qml in", target)
        ok = False
    return 0 if ok else 1


def safe():
    with tempfile.TemporaryDirectory(prefix="fenestra-safe-") as directory:
        root = Path(directory)
        shell = root / "config/quickshell"
        stage(shell)
        settings = json.loads((shell / "ui-style.default.json").read_text())
        settings.update(uiStyle="classic", sheenEnabled=False, glassBlur=False)
        (shell / "ui-style.json").write_text(json.dumps(settings))
        env = dict(os.environ, XDG_CONFIG_HOME=str(root / "config"),
                   XDG_CACHE_HOME=str(root / "cache"), XDG_STATE_HOME=str(root / "state"),
                   XDG_DATA_HOME=str(root / "data"), FENESTRA_NIRI_GLASS="0",
                   QT_QUICK_BACKEND="software")
        return subprocess.run(["qs", "-p", shell / "shell.qml"], env=env).returncode


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    for action in ("doctor", "safe", "update"):
        commands.add_parser(action)
    commands.add_parser("rollback").add_argument("snapshot")
    args = parser.parse_args()
    base = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    target = base / "quickshell"
    if args.action == "doctor":
        return doctor(target)
    if args.action == "safe":
        return safe()
    with (base / ".fenestra-update.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if args.action == "update":
            print(update(target))
        else:
            rollback(target, args.snapshot)


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error)) from error
