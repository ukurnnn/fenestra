"""Read-only file plan and exclusive, user-owned additions for install.sh."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shlex
import stat
import subprocess
import sys
import tempfile

import maintenance as maint
from in_shell_update import lock_busy, lock_path, status_path, target_dir, SLOT
from shell_updates import installed
from health import services

SOURCE = maint.SOURCE
NIRI_START = 'spawn-at-startup "qs"\n'


def snippet_source(args):
    """Keep the exact reviewed bytes for rendering, including unselected lines."""
    if args.backend == "unknown":
        raise ValueError("Choose --compositor niri or hyprland to generate snippets")
    directory = target_dir().parent / "fenestra" / "integrations"
    if directory.parent.is_symlink() or directory.is_symlink():
        raise ValueError("Refusing a linked integration directory")
    digest = hashlib.sha256(json.dumps([str(directory), args.backend, args.keys, args.integration]).encode())
    path = None
    data = b""
    if args.backend == "hyprland":
        path = SOURCE.parent / "integrations/hyprland/fenestra.lua"
    else:
        if args.integration:
            digest.update(hashlib.sha256(NIRI_START.encode()).digest())
        if args.keys:
            path = SOURCE / "tools/niri-binds.py"
    if path:
        if not stat.S_ISREG(path.lstat().st_mode) or path.resolve(strict=True) != path:
            raise ValueError(f"Unsupported snippet source: {path}")
        with os.fdopen(os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW), "rb") as stream:
            if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
                raise ValueError(f"Unsupported snippet source: {path}")
            data = stream.read()
        digest.update(hashlib.sha256(data).digest())
    if args.operation == "plan":
        print("Snippets SHA256:", digest.hexdigest())
    elif digest.hexdigest() != args.expected_snippets:
        raise ValueError("Snippet source changed after review. Preview again.")
    return directory, data


def snippets(backend, keys, integration, directory, source):
    if backend == "niri":
        if keys:
            # Execute only the bytes just hashed. Reopening the path could load
            # an unreviewed generator between verification and publication.
            module = {"__name__": "niri_binds"}
            exec(compile(source, "niri-binds.py", "exec"), module)
            yield directory / "niri-keys.kdl", module["render"]()
        if integration:
            yield directory / "niri-start.kdl", NIRI_START
    else:
        lua = source.decode("utf-8").splitlines()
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
    entries = []
    if args.keys or args.integration:
        entries = list(snippets(args.backend, args.keys, args.integration, *snippet_source(args)))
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
    for path, content in entries:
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


def release(args):
    if args.action == "rollback":
        if not SLOT.fullmatch(args.snapshot):
            raise ValueError("Expected a recovery directory name")
        digest = maint.recovery_digest(args.target, args.snapshot)
    elif args.action in ("copy", "update", "link"):
        revision, dirty = installed(SOURCE)
        stamp = revision if not dirty else ""
        if args.action == "link":
            digest, files = maint.release_manifest(SOURCE, existing=True)
        else:
            digest, files = maint.release_manifest(SOURCE, revision=stamp)
        if args.operation == "plan":
            print("Source:", stamp or "unversioned")
            print(f"Manifest: {len(files)} release files under {args.target}")
            for name in files:
                print("  +", shlex.quote(name))
    else:
        return
    if args.operation == "plan":
        print("Release SHA256:", digest)
    elif digest != args.expected_release:
        raise ValueError("Release changed after review. Preview again.")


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
        if args.action == "update" and maint.next_snapshot(target) != args.snapshot:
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
    release(args)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("operation", choices=("plan", "verify", "add", "slot"))
    parser.add_argument("target", type=Path)
    parser.add_argument("--action", default="none")
    parser.add_argument("--snapshot")
    parser.add_argument("--expected-release")
    parser.add_argument("--expected-snippets")
    parser.add_argument("--backend", choices=("niri", "hyprland", "unknown"))
    for flag in ("keys", "integration", "launch"):
        parser.add_argument("--" + flag, action="store_true")
    args = parser.parse_args()
    args.backend = args.backend or maint.session_backend()
    if args.operation == "slot":
        print(maint.next_snapshot(args.target))
    elif args.operation == "plan":
        plan(args)
    elif args.operation == "verify":
        release(args)
        if args.keys or args.integration:
            snippet_source(args)
    else:
        additions(args, write=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        sys.exit(str(exc))
