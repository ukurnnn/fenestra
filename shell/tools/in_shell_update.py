"""Explicit, pinned Fenestra self-update for a copied default installation.

The detached worker never uses a checkout or package manager on the user's behalf.
It stages a fresh public master snapshot, preserves runtime configuration after the
old process exits, and exchanges directories using the existing recovery protocol.
"""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import tempfile
import time
import tarfile

from maintenance import CHECK_SETTINGS, SettingsConflict, exchange, preserve_runtime, rollback
from shell_updates import read_revision as marker, REVISION

SOURCE = Path(__file__).resolve().parents[1]
URL = "https://github.com/ukurnnn/fenestra.git"
SLOT = re.compile(r"fenestra-recovery-[A-Za-z0-9_-]+")
OPERATION = re.compile(r"[0-9]{10,18}")
BUSY = {"fetching", "staging", "stopping", "starting", "restoring"}
PHASES = BUSY | {"done", "failed", "rolled-back", "rollback-done", "recovery-needed", "interrupted", "idle"}
MAX_ARCHIVE = 64 * 1024 * 1024
LEGACY_041 = "34ac7080b6a07977a6caa22e909494273655114e"


class UpdateError(Exception):
    pass


def xdg(name, fallback):
    value = os.environ.get(name, "")
    return Path(value) if os.path.isabs(value) else Path.home() / fallback


def target_dir():
    return xdg("XDG_CONFIG_HOME", ".config") / "quickshell"


def status_path():
    return xdg("XDG_STATE_HOME", ".local/state") / "fenestra" / "shell-update.json"


def lock_path(target):
    return target.parent / ".fenestra-update.lock"


def capability(target, source=SOURCE):
    if os.environ.get("FENESTRA_NO_SHELL_UPDATE_CHECK") == "1":
        return "disabled"
    if target.is_symlink() or source.resolve() != target.resolve():
        return "copy-only"
    if not target.is_dir() or not marker(target):
        return "unknown"
    if os.getuid() == 0 or not all(shutil.which(x) for x in ("git", "qs", "mv")):
        return "tools"
    try:
        helptext = subprocess.check_output(["mv", "--help"], timeout=3, text=True)
        if not all(flag in helptext for flag in ("--exchange", "--no-copy")):
            return "tools"
    except (OSError, subprocess.SubprocessError):
        return "tools"
    return ""


def clean_record(value):
    if not isinstance(value, dict):
        return {}
    def valid(pattern, text):
        return text if isinstance(text, str) and pattern.fullmatch(text) else ""
    phase = value.get("phase")
    rec = {"phase": phase if isinstance(phase, str) and phase in PHASES else "idle",
           "operation": valid(OPERATION, value.get("operation")),
           "error": value.get("error") if isinstance(value.get("error"), str) and re.fullmatch(r"[a-z-]{1,40}", value["error"]) else ""}
    recovery = value.get("recovery")
    if isinstance(recovery, dict):
        recovery = {"name": valid(SLOT, recovery.get("name")), "from": valid(REVISION, recovery.get("from")), "to": valid(REVISION, recovery.get("to"))}
        if all(recovery.values()):
            if value["recovery"].get("importsRestored") is True:
                recovery["importsRestored"] = True
            rec["recovery"] = recovery
    return rec


def read_record(path):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
        with os.fdopen(fd, "rb") as stream:
            if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
                return {}
            return clean_record(json.loads(stream.read(8192)))
    except (OSError, ValueError, UnicodeError):
        return {}


def write_record(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, mode="w", encoding="utf-8", delete=False) as stream:
        json.dump(clean_record(value), stream)
        name = Path(stream.name)
    try:
        os.replace(name, path)
    finally:
        name.unlink(missing_ok=True)


def lock_busy(target):
    try:
        fd = os.open(lock_path(target), os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
        with os.fdopen(fd, "rb") as stream:
            if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
                return True
            try:
                fcntl.flock(stream, fcntl.LOCK_SH | fcntl.LOCK_NB)
                return False
            except BlockingIOError:
                return True
    except OSError:
        return False


def recovery_valid(target, rec):
    recovery = rec.get("recovery", {})
    name = recovery.get("name", "")
    if not SLOT.fullmatch(name) or target.is_symlink() or marker(target) != recovery.get("to"):
        return False
    slot = target.parent / name
    old = slot / "quickshell"
    return not slot.is_symlink() and not old.is_symlink() and marker(old) == recovery.get("from")


def needs_imports(target, rec):
    recovery = rec.get("recovery", {})
    return (rec.get("phase") == "done" and recovery.get("from") == LEGACY_041
            and not recovery.get("importsRestored") and recovery_valid(target, rec))


def recover_imports(target, path):
    """Complete an old GUI worker's exchange under the updater lock.

    The 0.4.1 worker copies ordinary settings but leaves pre-import snapshots
    in the rollback slot. Never restore their contents as live settings.
    """
    rec = read_record(path)
    if not needs_imports(target, rec):
        return
    previous = target.parent / rec["recovery"]["name"] / "quickshell"
    for snapshot in previous.glob(".before-import-*"):
        dest = target / snapshot.name
        if os.path.lexists(dest) or snapshot.is_symlink() or not snapshot.is_dir():
            continue
        with tempfile.TemporaryDirectory(dir=target, prefix=".restore-") as staging:
            staged = Path(staging) / snapshot.name
            staged.mkdir(mode=0o700)
            for entry in snapshot.iterdir():
                if entry.name not in CHECK_SETTINGS or not stat.S_ISREG(entry.lstat().st_mode):
                    continue
                with os.fdopen(os.open(entry, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as src:
                    if not stat.S_ISREG(os.fstat(src.fileno()).st_mode):
                        continue
                    with (staged / entry.name).open("xb") as out:
                        os.fchmod(out.fileno(), 0o600)
                        shutil.copyfileobj(src, out)
            if not os.path.lexists(dest):
                staged.rename(dest)
    rec["recovery"]["importsRestored"] = True
    write_record(path, rec)


def status(target, path, source=SOURCE):
    rec = read_record(path)
    busy = lock_busy(target)
    if rec.get("phase") in BUSY and not busy:
        rec["phase"] = "interrupted"
    reason = capability(target, source)
    return dict(rec, available=not reason, reason=reason, busy=busy, revision=marker(target) if not reason else "",
                importRecovery=not reason and not busy and needs_imports(target, rec),
                rollbackAvailable=not reason and not busy and recovery_valid(target, rec))


def git_env():
    env = dict(os.environ, GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
               GIT_TERMINAL_PROMPT="0", GIT_OPTIONAL_LOCKS="0", GIT_CONFIG_COUNT="0")
    for key in list(env):
        if key in {"GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CONFIG_PARAMETERS", "GIT_CONFIG"} or key.startswith(("GIT_CONFIG_KEY_", "GIT_CONFIG_VALUE_")):
            env.pop(key, None)
    return env


def git(repo, *args, timeout=60):
    argv = ["git", "-c", "credential.helper=", "-c", "core.hooksPath=/dev/null", "-c", "protocol.ext.allow=never", "-C", str(repo), *args]
    return subprocess.check_output(argv, env=git_env(), timeout=timeout, stderr=subprocess.DEVNULL)


def fetch_repo(directory):
    repo = directory / "repo"
    git(directory, "clone", "--quiet", "--no-checkout", "--single-branch", "--branch", "master", "--no-tags", "--", URL, str(repo), timeout=120)
    return repo


def safe_relative(name):
    parts = PurePosixPath(name).parts
    if not parts or parts[0] != "shell" or any(x in ("..", ".", "") for x in parts) or name.startswith("/"):
        raise UpdateError("archive")
    return Path(*parts[1:])


def verify_local(repo, target, expected):
    """Only known Git-tracked code is read; runtime preferences are not hashed."""
    raw = git(repo, "ls-tree", "-rz", expected, "--", "shell")
    for row in raw.split(b"\0"):
        if not row:
            continue
        meta, name = row.split(b"\t", 1)
        mode, kind, oid = meta.split()
        relative = safe_relative(os.fsdecode(name))
        if relative == Path(".fenestra-revision"):
            continue
        path = target / relative
        if mode not in (b"100644", b"100755") or kind != b"blob" or not path.is_file() or any((target / Path(*relative.parts[:i])).is_symlink() for i in range(1, len(relative.parts)+1)):
            raise UpdateError("local-changes")
        size = path.stat().st_size
        if size > MAX_ARCHIVE:
            raise UpdateError("local-changes")
        digest = hashlib.sha1(f"blob {size}\0".encode())
        with path.open("rb") as stream:
            for block in iter(lambda: stream.read(65536), b""):
                digest.update(block)
        if digest.hexdigest().encode() != oid:
            raise UpdateError("local-changes")


def extract_snapshot(repo, revision, archive, dest):
    git(repo, "archive", "--format=tar", f"--output={archive}", revision, "shell")
    if archive.stat().st_size > MAX_ARCHIVE:
        raise UpdateError("archive")
    dest.mkdir()
    count, total = 0, 0
    with tarfile.open(archive, "r:") as tar:
        for member in tar:
            count += 1
            total += member.size
            if count > 5000 or total > MAX_ARCHIVE:
                raise UpdateError("archive")
            rel = safe_relative(member.name)
            path = dest / rel
            if member.isdir():
                path.mkdir(parents=True, exist_ok=True)
            elif member.isfile():
                path.parent.mkdir(parents=True, exist_ok=True)
                with tar.extractfile(member) as src, path.open("xb") as out:
                    shutil.copyfileobj(src, out)
                path.chmod(0o755 if member.mode & 0o111 else 0o644)
            else:
                raise UpdateError("archive")
    if marker(dest) != revision or not (dest / "shell.qml").is_file() or not (dest / "BarConfig.qml").is_file():
        raise UpdateError("archive")


class Shell:
    def __init__(self, target):
        self.target = target
        self.child = None
        self.env = {k:v for k,v in os.environ.items() if k not in {"QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"}}

    def run(self, *args, timeout=5):
        return subprocess.run(["qs", *args], env=self.env, capture_output=True, text=True, timeout=timeout, check=True)

    def instances(self, path=None):
        selected = path or self.target
        result = self.run("list", "-p", str(selected), "--json", "--any-display")
        if not result.stdout.lstrip().startswith("[") and (result.stdout + result.stderr).startswith("No running instances for "):
            return []
        rows = json.loads(result.stdout)
        if not isinstance(rows, list) or any(not isinstance(row, dict) or not re.fullmatch(r"[a-zA-Z0-9]+", str(row.get("id", ""))) for row in rows):
            raise UpdateError("instances")
        return rows

    def one(self):
        rows = self.instances()
        if len(rows) != 1:
            raise UpdateError("instances")
        return rows[0]["id"]

    def safe_to_stop(self, instance):
        if self.one() != instance or self.instances(self.target / "LockScreen.qml"):
            raise UpdateError("busy-shell")
        if self.run("ipc", "-i", instance, "call", "screenshot", "status").stdout.strip() != "idle":
            raise UpdateError("busy-shell")

    def stop(self, instance):
        self.run("kill", "-i", instance)
        deadline = time.monotonic() + 8
        while time.monotonic() < deadline:
            if self.child is not None:
                self.child.poll()
            if not self.instances() and (self.child is None or self.child.poll() is not None):
                return
            time.sleep(.15)
        raise UpdateError("stop")

    def start(self, *, require_new=False):
        if self.instances():
            if require_new:
                raise UpdateError("already-running")
            return self.wait_ready()
        # A detached session without qs -d keeps the actual child identifiable
        # during startup. Some daemon builds retain the IPC lock after quit.
        self.child = subprocess.Popen(["qs", "-p", str(self.target), "-n"], env=self.env,
                                      stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                      stderr=subprocess.DEVNULL, start_new_session=True)
        try:
            self.wait_ready(self.child)
        except (UpdateError, OSError, ValueError, subprocess.SubprocessError, KeyboardInterrupt):
            self.child.terminate()
            try:
                self.child.wait(timeout=3)
            except subprocess.TimeoutExpired:
                self.child.kill()
                self.child.wait()
            raise

    def wait_ready(self, child=None):
        deadline = time.monotonic() + 12
        while time.monotonic() < deadline:
            if child is not None and child.poll() is not None:
                raise UpdateError("Quickshell exited before IPC became ready")
            try:
                rows = self.instances()
                if len(rows) == 1 and child is not None and rows[0].get("pid", child.pid) != child.pid:
                    raise UpdateError("instances")
                if len(rows) == 1 and self.run("ipc", "-p", str(self.target), "call", "controlcenter", "isOpen", timeout=2).stdout.strip() in ("true", "false"):
                    # Confirm the process stays responsive after initial configuration load.
                    time.sleep(.5)
                    if (child is None or child.poll() is None) and self.run("ipc", "-p", str(self.target), "call", "controlcenter", "isOpen", timeout=2).stdout.strip() in ("true", "false"):
                        return
            except (OSError, subprocess.SubprocessError, ValueError):
                pass
            time.sleep(.25)
        raise UpdateError("start")

    def show_updates(self):
        try:
            self.run("ipc", "-p", str(self.target), "call", "controlcenter", "open", "shellupdates")
        except (OSError, subprocess.SubprocessError):
            pass

    def stop_new(self):
        rows = self.instances()
        if len(rows) > 1:
            raise UpdateError("instances")
        if rows:
            self.stop(rows[0]["id"])


def apply(target, path, record, expected, requested, shell, fetcher=fetch_repo):
    previous_recovery = record.get("recovery")
    slot = None
    old_identity = target.lstat()
    stop_attempted = False
    swapped = False
    def phase(name, error=""):
        record.update(phase=name, error=error)
        write_record(path, record)
    try:
        if marker(target) != expected or expected == requested:
            raise UpdateError("stale")
        old_instance = shell.one()
        shell.safe_to_stop(old_instance)
        phase("fetching")
        with tempfile.TemporaryDirectory(prefix="fenestra-upstream-") as temp:
            temp = Path(temp)
            repo = fetcher(temp)
            if git(repo, "rev-parse", "refs/remotes/origin/master").strip().decode() != requested:
                raise UpdateError("stale")
            try:
                git(repo, "merge-base", "--is-ancestor", expected, requested)
            except subprocess.CalledProcessError as exc:
                raise UpdateError("history") from exc
            verify_local(repo, target, expected)
            phase("staging")
            slot = Path(tempfile.mkdtemp(prefix="fenestra-recovery-", dir=target.parent))
            backup = slot / "quickshell"
            (slot / ".preparing").write_text(f"{old_identity.st_dev}:{old_identity.st_ino}\n", encoding="ascii")
            extract_snapshot(repo, requested, temp / "shell.tar", backup)
            if marker(target) != expected or target.is_symlink() or target.lstat().st_ino != old_identity.st_ino:
                raise UpdateError("stale")
            verify_local(repo, target, expected)
            shell.safe_to_stop(old_instance)
            phase("stopping")
            stop_attempted = True
            shell.stop(old_instance)
            if shell.instances(target / "LockScreen.qml"):
                raise UpdateError("busy-shell")
            verify_local(repo, target, expected)
            try:
                preserve_runtime(target, backup)
            except SettingsConflict as exc:
                raise UpdateError("settings-conflict") from exc
            record["recovery"] = {"name": slot.name, "from": expected, "to": requested}
            phase("starting")
            exchange(target, backup)
            swapped = True
            (slot / ".preparing").unlink(missing_ok=True)
            shell.start()
        phase("done")
        shell.show_updates()
    except (OSError, ValueError, subprocess.SubprocessError, UpdateError, tarfile.TarError) as exc:
        code = str(exc) if isinstance(exc, UpdateError) else "operation"
        if slot and not swapped:
            try:
                old = (slot / "quickshell").lstat()
                swapped = (old.st_dev, old.st_ino) == (old_identity.st_dev, old_identity.st_ino)
            except OSError:
                pass
        try:
            if swapped:
                phase("restoring", code)
                shell.stop_new()
                rollback(target, slot.name)
            if stop_attempted:
                shell.start()
            if previous_recovery:
                record["recovery"] = previous_recovery
            else:
                record.pop("recovery", None)
            if slot and not swapped:
                shutil.rmtree(slot, ignore_errors=True)
            phase("rolled-back" if swapped else "failed", code)
            if stop_attempted:
                shell.show_updates()
        except (OSError, ValueError, subprocess.SubprocessError, UpdateError):
            phase("recovery-needed", "restore")


def manual_rollback(target, path, record, expected, shell):
    def phase(name, error=""):
        record.update(phase=name, error=error)
        write_record(path, record)
    if marker(target) != expected or not recovery_valid(target, record):
        phase("failed", "stale"); return
    name = record["recovery"]["name"]
    previous = record["recovery"]["from"]
    stopped = swapped = False
    try:
        instance = shell.one()
        shell.safe_to_stop(instance)
        phase("restoring")
        stopped = True
        shell.stop(instance)
        if shell.instances(target / "LockScreen.qml"):
            raise UpdateError("busy-shell")
        rollback(target, name)
        swapped = True
        shell.start()
        record.pop("recovery", None)
        phase("rollback-done")
        shell.show_updates()
    except (OSError, ValueError, subprocess.SubprocessError, UpdateError) as exc:
        code = str(exc) if isinstance(exc, UpdateError) else "operation"
        swapped = swapped or marker(target) == previous
        try:
            if swapped:
                shell.stop_new()
                rollback(target, name)
            if stopped:
                shell.start()
            phase("failed", code)
        except (OSError, ValueError, subprocess.SubprocessError, UpdateError):
            phase("recovery-needed", "restore")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    sub.add_parser("status")
    sub.add_parser("recover-imports")
    a = sub.add_parser("apply"); a.add_argument("operation"); a.add_argument("expected"); a.add_argument("requested")
    r = sub.add_parser("rollback"); r.add_argument("operation"); r.add_argument("expected")
    args = parser.parse_args()
    target, path = target_dir(), status_path()
    if args.action == "status":
        print(json.dumps(status(target, path))); return
    if args.action != "recover-imports" and (not OPERATION.fullmatch(args.operation) or not REVISION.fullmatch(args.expected)
                                            or (args.action == "apply" and not REVISION.fullmatch(args.requested))):
        return 2
    reason = capability(target)
    if reason:
        return 3
    try:
        fd = os.open(lock_path(target), os.O_RDWR | os.O_CREAT | os.O_NONBLOCK | os.O_NOFOLLOW, 0o600)
    except OSError:
        return 4
    with os.fdopen(fd, "r+b") as lock:
        if not stat.S_ISREG(os.fstat(lock.fileno()).st_mode):
            return 4
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return 4
        if args.action == "recover-imports":
            recover_imports(target, path)
            return 0
        record = read_record(path)
        record.update(operation=args.operation, phase="staging", error="")
        write_record(path, record)
        if args.action == "apply":
            apply(target, path, record, args.expected, args.requested, Shell(target))
        else:
            manual_rollback(target, path, record, args.expected, Shell(target))


if __name__ == "__main__":
    raise SystemExit(main())
