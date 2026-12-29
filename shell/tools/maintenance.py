"""Diagnose, preview in isolation or exchange a Fenestra installation on Linux."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import runpy
import shutil
import stat
import subprocess
import sys
import tempfile

SOURCE = Path(__file__).resolve().parents[1]

# Read only the shell's known override objects, never profiles, clipboard data, logs
# or arbitrary JSON found next to the installation. Names below can safely enter the UI.
CHECK_SETTINGS = ("automation.json", "profile-rules.json", "bar-config.json", "color-presets.json", "dock-config.json", "font-config.json",
                  "language.json", "matugen-colors.json", "notification-config.json",
                  "screenshot-config.json", "ui-style.json", "weather.json", "widget-config.json")
# Command presence only. The optional helper for a feature may be absent on a
# working session, and a binary on PATH says nothing about a live service.
CHECK_TOOLS = ("qs", "quickshell", "qmllint", "python3", "git", "curl", "nmcli", "nm-connection-editor",
               "bluetoothctl", "busctl", "pipewire", "wireplumber", "wpctl", "pactl",
               "cliphist", "wl-copy", "wl-paste", "grim", "slurp", "wf-recorder", "wl-screenrec",
               "ffmpeg", "ffprobe", "xdg-open", "cava", "matugen", "awww", "swww", "waypaper",
               "fd", "sensors", "lspci", "light", "brightnessctl", "ddcutil", "powerprofilesctl",
               "pkexec", "upower", "headsetcontrol", "pacman", "checkupdates")
MAX_SETTING_BYTES = 512 * 1024


def _reject_json_constant(_):
    raise ValueError("Not JSON")


def setting_state(path):
    try:
        # Never follow an individual preferences-file link or wait on a FIFO. The
        # installation directory itself may still be linked, as with install --link.
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
        with os.fdopen(fd, "rb") as stream:
            if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
                return "unchecked"
            data = stream.read(MAX_SETTING_BYTES + 1)
        if len(data) > MAX_SETTING_BYTES:
            return "unchecked"
        return "ok" if isinstance(json.loads(data.decode("utf-8"), parse_constant=_reject_json_constant), dict) else "invalid"
    except FileNotFoundError:
        return "unset"
    except (ValueError, RecursionError):
        return "invalid"
    except OSError:
        return "unchecked"


def session_backend():
    # The detached updater can import this module without the compositor
    # adapter. Only diagnostics and the installer's read-only check need it.
    try:
        from hypr_ipc import selected_backend
    except ModuleNotFoundError as exc:
        if exc.name != "hypr_ipc":
            raise
        raise ValueError("Missing compositor adapter; check the Fenestra installation") from None
    return selected_backend()


def diagnostic_report(target):
    """Fixed vocabulary, bounded local reads; do not emit paths, values or exceptions."""
    installed = (target / "shell.qml").is_file() and (target / "BarConfig.qml").is_file()
    compositor = session_backend()
    tools = CHECK_TOOLS + (("niri",) if compositor == "niri" else ())
    from lock_pam import service_state
    return {"version": 1, "compositor": compositor,
            "install": ("linked" if target.is_symlink() else "directory") if installed else "missing",
            "tools": {name: shutil.which(name) is not None for name in tools},
            "lockPam": service_state(),
            "settings": {name: setting_state(target / name) for name in CHECK_SETTINGS}}


def runtime_file(path):
    # Release metadata belongs to the installed revision, not the user.
    # Copy it from the new source, and keep the old copy only in recovery.
    if path.name == "release-version.json":
        return False
    return (path.suffix == ".json" and not path.name.endswith(".default.json")
            or path.name.endswith(".json.bak") or path.name.startswith("ui-style.json.bak-")
            or path.name.startswith(".before-import-")
            or path.name in {"profiles", ".last-wallpaper-path"})


class SettingsConflict(ValueError):
    """Runtime data cannot be copied without dropping it or overwriting release files."""


def preserve_runtime(previous, dest):
    """Copy the user's settings, not the contents of their dotfile symlinks.

    dest is only a staging name: links must work after the exchange at previous.
    For linked installs, rebase relative links that point outside the checkout;
    leave links between settings in the same tree relative to one another.
    """
    old_root = previous.resolve()
    live_root = previous.parent.resolve() / previous.name

    def copy_entry(path, copy):
        mode = path.lstat().st_mode
        if stat.S_ISLNK(mode):
            text = os.readlink(path)
            subdir = path.relative_to(previous).parent
            origin = old_root / subdir
            pointed = Path(os.path.normpath(origin / text))
            in_old = pointed.is_relative_to(old_root)
            # A link into a checkout-only file (not release code or selected
            # runtime data) must not quietly break after moving a linked install.
            # With a copied install that file would only survive in recovery:
            # refuse the update instead of turning the backup into a live dependency.
            unstaged = False
            if in_old and pointed != old_root:
                rel = pointed.relative_to(old_root)
                unstaged = (not runtime_file(Path(rel.parts[0])) and not os.path.lexists(dest / rel)
                            and os.path.lexists(pointed))
            if unstaged and live_root == old_root:
                raise SettingsConflict("A linked settings target exists only in the current installation")
            if live_root != old_root and not os.path.isabs(text) and (not in_old or unstaged):
                text = os.path.join(os.path.relpath(origin, live_root / subdir), text)
            copy.symlink_to(text)
        elif stat.S_ISDIR(mode):
            copy.mkdir()
            for item in path.iterdir():
                copy_entry(item, copy / item.name)
            shutil.copystat(path, copy)
        elif stat.S_ISREG(mode):
            shutil.copy2(path, copy)
        else:
            raise SettingsConflict("Unsupported settings entry")

    for path in previous.iterdir():
        if runtime_file(path):
            copy = dest / path.name
            if os.path.lexists(copy):
                raise SettingsConflict("Settings conflict with release files")
            copy_entry(path, copy)
    # A release archive/checkout normally stages a 0755 directory (subject to
    # umask). Do not widen access to a user's private configuration after swap.
    dest.chmod(dest.stat().st_mode & previous.stat().st_mode & 0o777)


def runtime_entries(directory, names, root):
    top = Path(directory) == root
    return [name for name in names if name in {"__pycache__", ".settings.lock"} or name.startswith(".before-import-")
            or (top and runtime_file(Path(name)))]


def excluded(directory, names):
    # Shared with the installer manifest. Provenance is generated, never copied.
    ignore = runtime_entries(directory, names, SOURCE)
    if Path(directory) == SOURCE:
        ignore.append(".fenestra-revision")
    return ignore


def release_manifest(root, *, revision=None, existing=False):
    """Hash release paths, modes and individual contents, excluding private runtime data.

    A copy predicts the generated revision stamp. Links and recovery trees
    use the actual stamp. Staging is checked in full before runtime migration.
    """
    records = []

    def failed(error):
        raise error

    root_mode = root.lstat().st_mode
    if not stat.S_ISDIR(root_mode):
        raise ValueError(f"Expected an unlinked release directory: {root}")
    records.append((".", stat.S_IMODE(root_mode), None))
    for parent, dirs, names, fd in os.fwalk(root, onerror=failed):
        ignore = set()
        if revision is not None:
            ignore = set(excluded(parent, dirs + names))
        elif existing:
            ignore = set(runtime_entries(parent, dirs + names, root))
        dirs[:] = [name for name in dirs if name not in ignore]
        for name in dirs + names:
            if name in ignore:
                continue
            relative = str((Path(parent) / name).relative_to(root))
            mode = os.stat(name, dir_fd=fd, follow_symlinks=False).st_mode
            if stat.S_ISDIR(mode):
                records.append((relative, stat.S_IMODE(mode), None))
                continue
            if not stat.S_ISREG(mode):
                raise ValueError(f"Unsupported release file: {relative}")
            flags = os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW
            with os.fdopen(os.open(name, flags, dir_fd=fd), "rb") as stream:
                mode = os.fstat(stream.fileno()).st_mode
                if not stat.S_ISREG(mode):
                    raise ValueError(f"Unsupported release file: {relative}")
                digest = hashlib.sha256()
                for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                    digest.update(chunk)
            records.append((relative, stat.S_IMODE(mode), digest.hexdigest()))
    if revision:
        records.append((".fenestra-revision", 0o600, hashlib.sha256((revision + "\n").encode()).hexdigest()))
    records.sort()
    digest = hashlib.sha256(json.dumps(records, separators=(",", ":")).encode()).hexdigest()
    return digest, [name for name, _, content in records if content is not None]


def stage(dest, previous=None, expected_release=None):
    # Load the checkout's stamping helper before copying. Do not execute a
    # replacement installed in its place while the payload was being staged.
    helper = SOURCE / "tools/shell_updates.py"
    if not stat.S_ISREG(helper.lstat().st_mode) or helper.resolve(strict=True) != helper:
        raise ValueError("Unsafe release stamping helper")
    stamp_copy = runpy.run_path(str(helper))["stamp_copy"]
    # Never dereference a release link substituted during a reviewed copy.
    shutil.copytree(SOURCE, dest, ignore=excluded, symlinks=expected_release is not None)
    stamp_copy(SOURCE, dest)
    if expected_release is not None and release_manifest(dest)[0] != expected_release:
        raise ValueError("Staged release changed after review. Preview again.")
    if previous:
        preserve_runtime(previous, dest)


def exchange(target, backup):
    # Both names remain usable even if the process is interrupted.
    subprocess.run(["mv", "--exchange", "--no-copy", "-T", "--", backup, target], check=True)


def next_snapshot(target):
    """Reserve nothing during preview. mkdir below fails closed if the slot is taken."""
    entry = target.lstat()
    prefix = f"fenestra-recovery-{entry.st_ino:x}-{entry.st_ctime_ns:x}"
    name = prefix
    i = 0
    while os.path.lexists(target.parent / name):
        i += 1
        name = f"{prefix}-{i}"
    return name


def update(target, snapshot=None, expected_release=None):
    if target.resolve() == SOURCE:
        raise ValueError("Use a separate checkout as the update source")
    if target.resolve().is_relative_to(SOURCE) or SOURCE.is_relative_to(target.resolve()):
        raise ValueError("Source and destination must be separate trees")
    if not (target / "shell.qml").is_file() or not (target / "BarConfig.qml").is_file():
        raise ValueError("Expected an existing Fenestra installation")
    old = target.lstat()  # preserve the identity of a link itself, not its destination
    name = next_snapshot(target)
    if snapshot is not None and name != snapshot:
        raise ValueError("Target changed since review. Preview again.")
    slot = target.parent / name
    slot.mkdir(mode=0o700)
    backup = slot / "quickshell"
    # Record the original directory-entry identity *before* the stage can look like
    # a complete install. If killed at either side of exchange, recovery can tell
    # a staged upgrade from the actual old installation. No path or settings inside.
    preparing = slot / ".preparing"
    preparing.write_text(f"{old.st_dev}:{old.st_ino}\n", encoding="ascii")
    stage(backup, target, expected_release)
    if not os.path.samestat(old, target.lstat()):
        raise ValueError("Target changed during staging")
    exchange(target, backup)
    preparing.unlink()
    return slot.name


def inspect_snapshot(target, name):
    if not name.startswith("fenestra-recovery-") or Path(name).name != name:
        raise ValueError("Expected a recovery directory name")
    slot = target.parent / name
    if slot.is_symlink() or not slot.is_dir() or slot.stat().st_uid != os.getuid():
        raise ValueError("Expected an owned recovery directory, not a link")
    backup = slot / "quickshell"
    preparing = slot / ".preparing"
    if os.path.lexists(preparing):
        # Crash before exchange: backup may be fully staged, but it is NOT the old
        # shell. Crash after exchange: the original entry now resides at backup.
        try:
            entry = backup.lstat()
            expected = f"{entry.st_dev}:{entry.st_ino}\n".encode("ascii")
            flags = os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW
            with os.fdopen(os.open(preparing, flags), "rb") as marker:
                matched = stat.S_ISREG(os.fstat(marker.fileno()).st_mode) and marker.read(96) == expected
        except OSError:
            matched = False
        if not matched:
            raise ValueError("Incomplete staging directory; no previous installation to restore")
    # A relative symlink stored one level deeper in the recovery directory may
    # appear broken there. Check it at its *restored* location and preserve its text.
    restored = target.parent / os.readlink(backup) if backup.is_symlink() else backup
    if not (restored / "shell.qml").is_file():
        raise ValueError("Missing recovery copy")
    return restored


def recovery_digest(target, name):
    restored = inspect_snapshot(target, name)
    backup = target.parent / name / "quickshell"
    link = os.readlink(backup) if backup.is_symlink() else None
    digest, _ = release_manifest(restored, existing=True)
    return hashlib.sha256(json.dumps([link, digest]).encode()).hexdigest()


def rollback(target, name, expected_release=None):
    if expected_release is None:
        inspect_snapshot(target, name)
    elif recovery_digest(target, name) != expected_release:
        raise ValueError("Recovery copy changed after review. Preview again.")
    slot = target.parent / name
    # The old install is verified. From here on either side of a second atomic
    # exchange can be valid, just like a completed snapshot (legacy copies too).
    (slot / ".preparing").unlink(missing_ok=True)
    exchange(target, slot / "quickshell")


def stopped_shell(target):
    from in_shell_update import Shell, UpdateError
    shell = Shell(target)
    try:
        busy = shell.instances() or shell.instances(target / "LockScreen.qml")
    except UpdateError as exc:
        raise ValueError("Cannot verify Quickshell instance list") from exc
    if busy:
        raise ValueError("Quickshell or LockScreen is running. Stop it yourself before continuing.")
    return shell


def launch(target):
    """Explicit launch only. On failure terminate only our own child, never a session by name."""
    from in_shell_update import UpdateError
    shell = stopped_shell(target)
    try:
        shell.start(require_new=True)
    except (UpdateError, OSError, ValueError, subprocess.SubprocessError, KeyboardInterrupt) as exc:
        raise ValueError("Quickshell launch or IPC check failed") from exc
    print("Quickshell started. IPC responded twice.")


def doctor(target, as_json=False):
    report = diagnostic_report(target)
    if as_json:
        print(json.dumps(report, separators=(",", ":")))
    else:
        print("Fenestra installation:", report["install"])
        print("Session compositor (environment only):", report["compositor"])
        print("Session lock PAM (syntax only; authentication NOT tested):", report["lockPam"])
        for tool, found in report["tools"].items():
            print(tool, "available" if found else "missing")
        for name, state in report["settings"].items():
            if state != "unset":
                print(name, state)
    return int(report["install"] == "missing" or not report["tools"]["qs"]
               or (report["compositor"] == "niri" and not report["tools"]["niri"])
               or any(state in {"invalid", "unchecked"} for state in report["settings"].values()))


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
                   FENESTRA_NO_EXTENSIONS="1", FENESTRA_NO_AUTOMATION="1", FENESTRA_NO_SHELL_UPDATE_CHECK="1",
                   QT_QUICK_BACKEND="software")
        return subprocess.run(["qs", "-p", shell / "shell.qml"], env=env).returncode


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    commands.add_parser("compositor", help="print the selected session backend without contacting it")
    commands.add_parser("doctor").add_argument("--json", action="store_true",
        help="machine-readable, privacy-limited local health report")
    for action in ("safe", "update", "launch"):
        commands.add_parser(action)
    commands.add_parser("rollback").add_argument("snapshot")
    parser.add_argument("--expected-snapshot")
    parser.add_argument("--expected-release")
    parser.add_argument("--verify-launch", action="store_true")
    args = parser.parse_args()
    base = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    target = base / "quickshell"
    if args.action == "compositor":
        print(session_backend())
        return 0
    if args.action == "doctor":
        return doctor(target, as_json=args.json)
    if args.action == "safe":
        return safe()
    if args.action == "launch":
        return launch(target)
    # Use the same non-following, nonblocking lock as the in-shell updater.
    # Queuing a terminal update behind a GUI update can otherwise undo the
    # newly installed revision using the now-stale checkout.
    from in_shell_update import lock_path, marker, status_path, write_record, recovery_valid
    fd = os.open(lock_path(target), os.O_RDWR | os.O_CREAT | os.O_NONBLOCK | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "r+b") as lock:
        if not stat.S_ISREG(os.fstat(lock.fileno()).st_mode):
            raise ValueError("Invalid Fenestra update lock")
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise ValueError("Another Fenestra update is running; retry after it finishes") from None
        # A same-user process can belong to another display or a different
        # config. Only query the exact target, and only on apply, never in doctor.
        from health import services
        if args.verify_launch or services()["qs"] == "running":
            stopped_shell(target)
        if args.action == "update":
            name = update(target, args.expected_snapshot, args.expected_release)
            print(name)
            # Terminal repair may have replaced a copy left in recovery-needed
            # by an earlier GUI operation. It is not a GUI launch verification,
            # so use idle rather than done. Expose a new recovery entry only
            # when both directories have a verifiable, distinct revision.
            previous = target.parent / name / "quickshell"
            before, after = marker(previous), marker(target)
            record = {"phase": "idle"}
            if before and after and before != after:
                record["recovery"] = {"name": name, "from": before, "to": after}
                if not recovery_valid(target, record):
                    record.pop("recovery")
        else:
            rollback(target, args.snapshot, args.expected_release)
            name = args.snapshot
            record = {"phase": "idle"}
        if args.verify_launch:
            try:
                launch(target)
            except (OSError, ValueError, subprocess.SubprocessError, KeyboardInterrupt) as exc:
                rollback(target, name)
                raise ValueError(f"{exc}. Previous configuration restored. Recovery: {name}") from exc
        try:
            write_record(status_path(), record)
        except OSError:
            # The exchange completed; don't present it as a failed update.
            print("Configuration exchanged, but the updater status could not be refreshed.", file=sys.stderr)


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        raise SystemExit(str(error)) from error
