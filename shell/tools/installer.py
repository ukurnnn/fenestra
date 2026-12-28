"""Read-only file plan and exclusive, user-owned additions for install.sh."""
import argparse
import hashlib
import os
from pathlib import Path
import runpy
import shlex
import subprocess
import sys
import tempfile

import maintenance as maint
from in_shell_update import lock_busy, lock_path, status_path, target_dir, SLOT
from shell_updates import installed
from health import services

SOURCE = maint.SOURCE


def snippets(backend, keys, integration):
    if not (keys or integration):
        return
    if backend == "unknown":
        raise ValueError("Choose --compositor niri or hyprland to generate snippets")
    directory = target_dir().parent / "fenestra" / "integrations"
    if directory.parent.is_symlink() or directory.is_symlink():
        raise ValueError("Refusing a linked integration directory")
    if backend == "niri":
        if keys:
            yield directory / "niri-keys.kdl", runpy.run_path(str(SOURCE / "tools/niri-binds.py"))["render"]()
        if integration:
            yield directory / "niri-start.kdl", 'spawn-at-startup "qs"\n'
    else:
        example = SOURCE.parent / "integrations/hyprland/fenestra.lua"
        lua = example.read_text(encoding="utf-8").splitlines()
        if keys:
            yield directory / "hyprland-keys.lua", "".join(line + "\n" for line in lua if line.startswith("hl.bind("))
        if integration:
            start = lua.index('hl.on("hyprland.start", function()')
            yield directory / "hyprland-start.lua", "\n".join(lua[start:lua.index("end)", start) + 1]) + "\n"


def additions(args, write=False):
    default = target_dir()
    if args.target != default.parent.resolve() / default.name:
        if args.keys or args.integration or args.launch or args.action in ("update", "rollback"):
            raise ValueError("Use the default XDG config path for this operation")
        return
    if args.action in ("copy", "link", "update"):
        command = Path.home() / ".local/bin/fenestra"
        source = args.target / "tools/fenestra"
        if os.path.lexists(command):
            if not command.is_symlink() or command.readlink() != source:
                print(f"Conflict: keeping {command}. Use ./fenestra doctor from the checkout.")
        elif write:
            command.parent.mkdir(parents=True, exist_ok=True)
            command.symlink_to(source)
        else:
            print(f"CLI: {command} -> {source}")
    for path, content in snippets(args.backend, args.keys, args.integration):
        if os.path.lexists(path):
            if path.is_symlink() or not path.is_file() or path.stat().st_size != len(content.encode()) or path.read_bytes() != content.encode():
                raise ValueError(f"Conflict: refusing to replace {path}")
            print(f"Already present: {path}")
        elif write:
            path.parent.mkdir(parents=True, exist_ok=True)
            # Atomic publication without replacing a file created while reviewing.
            with tempfile.NamedTemporaryFile(dir=path.parent, mode="w", encoding="utf-8") as temp:
                temp.write(content)
                temp.flush()
                os.link(temp.name, path)
        else:
            print(f"Snippet: {path} (manual merge only, check existing binds and startup)")
            print(content.rstrip())


def manifest():
    """Walk only the checkout. Never read arbitrary user files to compute a plan."""
    files = []
    for root, dirs, names in os.walk(SOURCE):
        ignore = maint.excluded(root, dirs + names)
        dirs[:] = [d for d in dirs if d not in ignore]
        if any((Path(root) / d).is_symlink() for d in dirs):
            raise ValueError(f"Refusing a linked release directory under {root}")
        for name in set(names) - set(ignore):
            file = Path(root) / name
            if not file.is_file() or file.is_symlink():
                raise ValueError(f"Unsupported release file: {file}")
            files.append(str(file.relative_to(SOURCE)))
    revision, dirty = installed(SOURCE)
    if revision and not dirty:
        files.append(".fenestra-revision")
    digest = hashlib.sha256()
    for name in sorted(files):
        if name != ".fenestra-revision":
            digest.update((SOURCE / name).read_bytes())
    print("Source:", revision if revision and not dirty else "unversioned", digest.hexdigest()[:16])
    return sorted(files)


def plan(args):
    target = args.target
    status = services()
    print(f"Session: {args.backend} | " + "  ".join(f"{key}={value}" for key, value in status.items()))
    if args.action != "none":
        print(f"Config: {args.action}  {target}")
    if args.action in ("update", "rollback"):
        if lock_path(target).is_symlink() or lock_busy(target):
            raise ValueError("Another Fenestra update is running or the update lock is unsafe")
        helptext = subprocess.check_output(["mv", "--help"], text=True)
        if "--exchange" not in helptext or "--no-copy" not in helptext:
            raise ValueError("Atomic exchange requires GNU mv with --exchange --no-copy")
        if not (target / "shell.qml").is_file() or not (target / "BarConfig.qml").is_file():
            raise ValueError("No existing Fenestra config found. Use --copy or --link.")
        if args.action == "update" and (target.resolve().is_relative_to(SOURCE) or SOURCE.is_relative_to(target.resolve())):
            raise ValueError("Use a separate source. Update a linked checkout with Git.")
        if args.action == "rollback":
            if not SLOT.fullmatch(args.snapshot):
                raise ValueError("Expected a recovery directory name")
            maint.inspect_snapshot(target, args.snapshot)
        elif maint.next_snapshot(target) != args.snapshot:
            raise ValueError("Configuration changed. Preview again.")
        print(f"Exchange: {target} <-> {target.parent / args.snapshot / 'quickshell'}")
        print(f"Lock: {lock_path(target)}\nStatus: {status_path()}")
        print(f"Undo: ./install.sh --rollback {args.snapshot}")
        if status["qs"] == "running" or args.launch:
            print("Instance check: qs list for the target and LockScreen before exchange")
        print("Stop Quickshell before applying. Both trees are retained, including local edits.")
        if args.action == "update":
            for entry in sorted(target.iterdir()):
                if maint.runtime_file(entry):
                    state = maint.setting_state(entry) if entry.name in maint.CHECK_SETTINGS else ""
                    print("Preserve:", shlex.quote(entry.name), state)
                    if state == "invalid":
                        raise ValueError(f"Invalid JSON in {entry.name}. Repair it first. See ./fenestra doctor")
                    if not (entry.is_symlink() or entry.is_file() or entry.is_dir()):
                        raise ValueError(f"Unsupported settings entry: {entry.name}")
                elif not (SOURCE / entry.name).exists():
                    print("Recovery only:", shlex.quote(entry.name))
    if args.action == "link":
        print(f"Link: {target} -> {SOURCE}")
    if args.launch:
        print("Launch: qs -p", shlex.quote(str(target)), "-n | check IPC twice, leave running on success")
    additions(args)
    if args.action in ("copy", "update"):
        files = manifest()
        print(f"Manifest: {len(files)} release files under {target}")
        for name in files:
            print("  +", shlex.quote(name))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("operation", choices=("plan", "add", "slot"))
    parser.add_argument("target", type=Path)
    parser.add_argument("--action", default="none")
    parser.add_argument("--snapshot")
    parser.add_argument("--backend", choices=("niri", "hyprland", "unknown"))
    for flag in ("keys", "integration", "launch"):
        parser.add_argument("--" + flag, action="store_true")
    args = parser.parse_args()
    args.backend = args.backend or maint.session_backend()
    if args.operation == "slot":
        print(maint.next_snapshot(args.target))
    elif args.operation == "plan":
        plan(args)
    else:
        additions(args, write=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        sys.exit(str(exc))
