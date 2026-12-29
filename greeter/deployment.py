"""Plan as the desktop user. Apply a frozen pair with an isolated Linux worker."""
import base64
import ctypes
from datetime import datetime, timezone
import fcntl
import grp
import hashlib
import json
import os
from pathlib import Path
import pwd
import re
import secrets
import shutil
import signal
import stat
import subprocess
import sys
import tempfile

ETC = Path("/etc")
ROOT = (0, 0)
GREETER = ETC / "xdg/quickshell/greeter"
RULE = "50-greeter.rules"
POLKIT = ETC / "polkit-1/rules.d" / RULE
STORE = GREETER.parent / ".fenestra-greeter"
PENDING = STORE / "pending"
SLOT = re.compile(r"backup-[0-9a-f]{16}")
MARKER = ".fenestra-manifest.json"
# The checkout shares these exact files with the lock screen. Never resolve
# an arbitrary symlink supplied in their place, including a linked ancestor.
LINKS = {
    "palette.py": "../shell/tools/greeter-palette.py",
    "greeter_displays.py": "../shell/tools/greeter_displays.py",
    **{name: "../shell/lock/" + name for name in
       ("SeatBackdrop.qml", "SeatBrand.qml", "SeatKeyboard.qml", "LockBattery.qml", "Indicators.js")},
}
FILES = {"launch.sh", "shell.qml", "sessions.py", "NetworkStatus.qml", *LINKS}
# SHA-256 of canonical {basename: sha256(bytes)} from the actual deploy.sh
# payloads in Git, with checkout links materialized. Never learn these from
# the untrusted target, or accept a subset or a mixture of two releases.
LEGACY = {
    "f760db8e1c7b43a416577643bf32ff4b22b301b4e36558fa36ff1b8b47e35238": "0.1.0",
    "e64b6ab0bf552f62b7290ee828b2aaac641e04408f1be11a47d90e46f1de1c46": "0.2–0.3",
    "0f76ada9adeecf64c07cc6534a6cd3bc1ed58f1bcde835652b01d4e178596df3": "0.4.0",
    "07c79f2363690d4472fdc6fac2f503229f7b406652481599215ddba978f00622": "0.4.1–0.5.0",
    "661ebb54143bd23cc175a17b998da4e8ea542f113a549cee7a8d193610e7da0a": "f9967a9",
    "050b67e4966f83bd8057fd686152951f0183c939a82a259dda847f257fcdc29d": "1f3c669",
    "0cfb8c597c83dd4e9b276fa0f5b04a8646e29838c2d729775214c8dfb99c47f3": "Greeter 2.0",
}
LEGACY_RULE = "4999e297b1c4277e03963313158945a1e83041a538a014c8ef2ac74dcef5c6ec"
MAX_BYTES = 2 * 1024 * 1024


def require(condition, message):
    if not condition:
        raise ValueError(message)


def encode(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":")).encode()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def hashes(files):
    return {name: sha(data) for name, data in files.items()}


def manifest(digests):
    return encode({"format": "fenestra-greeter-v1", "files": digests}) + b"\n"


def mode(name):
    return 0o755 if name == "launch.sh" else 0o644


def owner(st):
    return st.st_uid, st.st_gid


def greeter_account():
    try:
        return pwd.getpwnam("greeter").pw_uid, grp.getgrnam("greeter").gr_gid
    except KeyError:
        return None


def metadata(path):
    try:
        return path.lstat()
    except FileNotFoundError:
        return None


def identity(path):
    st = metadata(path)
    return [st.st_dev, st.st_ino] if st else None


def trusted(path, private=False):
    st = path.lstat()
    require(stat.S_ISDIR(st.st_mode) and st.st_uid == ROOT[0] and not st.st_mode & 0o022,
            f"Unsafe parent directory: {path}")
    if private:
        require(owner(st) == ROOT and stat.S_IMODE(st.st_mode) == 0o700, f"Unsafe backup: {path}")


def read_file(path, *, directory=None, account=None, permissions=None):
    # lstat alone cannot protect a greeter-owned directory. Validate the
    # opened inode, without following a link or blocking on a FIFO.
    original = os.stat(path, dir_fd=directory, follow_symlinks=False)
    require(stat.S_ISREG(original.st_mode), f"Unsafe file: {path}")
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW, dir_fd=directory)
    with os.fdopen(fd, "rb") as stream:
        st = os.fstat(fd)
        require(os.path.samestat(original, st) and st.st_nlink == 1, f"Unsafe file: {path}")
        if account is not None:
            require(owner(st) == account and stat.S_IMODE(st.st_mode) == permissions,
                    f"Unexpected owner or mode: {path}")
        data = stream.read(MAX_BYTES + 1)
        require(len(data) <= MAX_BYTES, f"Oversized file: {path}")
        return data


def directory_files(path):
    fd = os.open(path, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        st = os.fstat(fd)
        account = owner(st)
        require(stat.S_IMODE(st.st_mode) == 0o755 and
                (account == ROOT or account == greeter_account()), f"Unexpected owner or mode: {path}")
        names = set(os.listdir(fd))
        require(names <= FILES | {MARKER}, f"Unknown files in {path}")
        files = {name: read_file(name, directory=fd, account=account, permissions=mode(name))
                 for name in names}
        require(names == set(os.listdir(fd)), f"Directory changed: {path}")
        return account, files
    finally:
        os.close(fd)


def pair(directory, rule, *, preview=False):
    """Return a content and ownership description, plus bytes for a restore."""
    files = {}
    account = None
    version = "absent"
    rule_hash = None
    if metadata(directory):
        account, files = directory_files(directory)
        if MARKER in files:
            require(account == ROOT and files.keys() == FILES | {MARKER}, "Unexpected managed layout")
            marker = files[MARKER]
            rule_hash = json.loads(marker)["files"][RULE]
            expected = hashes({k: v for k, v in files.items() if k != MARKER})
            require(isinstance(rule_hash, str) and re.fullmatch("[a-f0-9]{64}", rule_hash)
                    and marker == manifest({**expected, RULE: rule_hash}), "Greeter manifest mismatch")
            version = "managed"
        else:
            version = LEGACY.get(sha(encode(hashes(files))))
            require(version, f"Unrecognized legacy Greeter manifest: {directory}")
            rule_hash = LEGACY_RULE
    deferred = False
    try:
        if metadata(rule):
            data = read_file(rule, account=ROOT, permissions=0o644)
            require(sha(data) == rule_hash, f"Unrecognized Polkit rule: {rule}")
            files[RULE] = data
        else:
            require(rule_hash is None, f"Missing managed Polkit rule: {rule}")
    except PermissionError:
        # Some distributions restrict rules.d traversal to root and polkitd.
        # Pin the *only* acceptable result. Never treat EACCES as absence.
        if not preview:
            raise
        deferred = True
    digests = hashes(files)
    if rule_hash:
        digests[RULE] = rule_hash
    return {"owner": list(account) if account else None, "version": version,
            "hashes": digests}, files, deferred


def parents():
    return (ETC, ETC / "xdg", GREETER.parent, ETC / "polkit-1", POLKIT.parent)


def inspect(*, preview=False):
    paths = {}
    for path in (*parents(), STORE, GREETER, POLKIT):
        try:
            if metadata(path) and path not in (GREETER, POLKIT):
                trusted(path, private=path == STORE)
            paths[str(path)] = identity(path)
        except PermissionError:
            if not preview or path not in (POLKIT.parent, POLKIT):
                raise
    before, _, deferred = pair(GREETER, POLKIT, preview=preview)
    return {"before": before, "paths": paths}, deferred


def sources(src):
    files = {}
    for name in sorted(FILES | {RULE}):
        path = src / name
        if name in LINKS and path.is_symlink():
            require(os.readlink(path) == LINKS[name], f"Unexpected checkout link: {path}")
            path = src.parent / LINKS[name].removeprefix("../")
            require(not path.parent.is_symlink() and not path.parent.parent.is_symlink(),
                    f"Linked checkout directory: {path.parent}")
        files[name] = read_file(path)
    return files


def preview_install(state, files, deferred, digest):
    before = state["before"]
    if not before["owner"]:
        action = "install"
    elif before["version"] != "managed":
        who = "root:root" if tuple(before["owner"]) == ROOT else "greeter:greeter"
        action = f"migrate {before['version']} ({who})"
    elif before["hashes"] == hashes(files):
        action = "already current (verify only)"
    else:
        action = "update"
    print("Greeter action:", action)
    print(f"  root:root 0755 {GREETER}/")
    for name, digest_file in sorted(hashes(files).items()):
        path = POLKIT if name == RULE else GREETER / name
        print(f"  {mode(name):04o} {digest_file}  {path}")
    print("Polkit grants login1 reboot/power-off to greeter. No service restart or display manager switch.")
    if deferred:
        print("Polkit path restricted. sudo must verify the exact expected state before writing.")
    print(f"Backup: {STORE}/backup-… | Undo: ./greeter/deploy.sh --rollback NAME")
    print("Greeter SHA256:", digest)


def sync_dir(path):
    fd = os.open(path, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def write_file(path, data, account, permissions=0o600):
    with path.open("xb") as stream:
        stream.write(data)
        stream.flush()
        os.fchown(stream.fileno(), *account)
        os.fchmod(stream.fileno(), permissions)
        os.fsync(stream.fileno())


def stage(work, files, account):
    if not files:  # uninstall or undo first install
        return
    directory = work / "greeter"
    directory.mkdir(mode=0o700)
    for name in sorted(files.keys() - {RULE}):
        require(name in FILES | {MARKER}, "Invalid staged name")
        write_file(directory / name, files[name], account, mode(name))
    os.chown(directory, *account)
    directory.chmod(0o755)
    sync_dir(directory)
    # No *.rules files in rules.d until the actual atomic publication.
    write_file(work / "polkit", files[RULE], ROOT, 0o644)


def rename(source, dest, exchange=False):
    """Linux RENAME_NOREPLACE or RENAME_EXCHANGE. Never fall back to copy."""
    call = ctypes.CDLL(None, use_errno=True).renameat2
    if call(-100, os.fsencode(source), -100, os.fsencode(dest), 2 if exchange else 1):
        err = ctypes.get_errno()
        raise OSError(err, os.strerror(err), str(dest))


def targets(work):
    return ((GREETER, work / "greeter"), (POLKIT, work / "polkit"))


def entries(work):
    return [[identity(live), identity(saved)] for live, saved in targets(work)]


def switch(work, journal, *, undo=False):
    # For absent -> present and present -> absent use a single no-clobber
    # rename. For upgrades both old and new names exist throughout.
    steps = list(zip(targets(work), journal["entries"]))
    for (live, saved), original in (reversed(steps) if undo else steps):
        current = [identity(live), identity(saved)]
        if undo and current == original:
            continue  # SIGKILL before this rename, or already recovered
        require(current == (original[::-1] if undo else original), f"Path changed: {live}")
        if all(current):
            rename(saved, live, exchange=True)
        elif current[0]:
            rename(live, saved)
        else:
            rename(saved, live)
        sync_dir(live.parent)
        sync_dir(work)


def read_journal(work):
    trusted(work, private=True)
    require(set(os.listdir(work)) <= {"journal.json", "greeter", "polkit"}, "Foreign backup entries")
    data = read_file(work / "journal.json", account=ROOT, permissions=0o600)
    return json.loads(data)


def backup_pair(work):
    return pair(work / "greeter", work / "polkit")


def recover():
    if not metadata(PENDING):
        print("No interrupted Greeter transaction.")
        return
    journal = read_journal(PENDING)
    # A previous process may have died between any two moves. Check
    # both split pairs *before* republishing a legacy login directory.
    paths = []
    for (live, saved), original in zip(targets(PENDING), journal["entries"]):
        current = [identity(live), identity(saved)]
        require(current in (original, original[::-1]), f"Recovery path changed: {live}")
        paths.append((live, saved) if current == original else (saved, live))
    for key, locations in zip(("before", "after"), zip(*paths)):
        require(pair(*locations)[0] == journal[key], f"Recovery {key} manifest changed")
    # Inodes, not a phase counter written after each rename, identify exactly
    # which moves reached disk. Recovery can itself be safely interrupted.
    switch(PENDING, journal, undo=True)
    require(pair(GREETER, POLKIT)[0] == journal["before"], "Restored pair changed; inspect it manually")
    discarded = STORE / (".aborted-" + secrets.token_hex(8))
    rename(PENDING, discarded)
    sync_dir(STORE)
    shutil.rmtree(discarded)
    print("Restored both previous paths.")


def transact(before, files, account):
    slot = "backup-" + secrets.token_hex(8)
    work = Path(tempfile.mkdtemp(prefix=".stage-", dir=STORE))
    try:
        trusted(work, private=True)
        stage(work, files, account)
        after = backup_pair(work)[0]
        require(after["hashes"] == hashes(files), "Staging verification failed")
        journal = {"before": before, "after": after, "entries": entries(work)}
        write_file(work / "journal.json", encode(journal), ROOT)
        sync_dir(work)
        # Re-read even on migration: the old login account can still write
        # inside its own directory. Verify the displaced tree again below.
        require(pair(GREETER, POLKIT)[0] == before, "Greeter changed during staging")
        rename(work, PENDING)
        sync_dir(STORE)
        switch(PENDING, journal)
        require(pair(GREETER, POLKIT)[0] == after and backup_pair(PENDING)[0] == before,
                "Publication verification failed")
        rename(PENDING, STORE / slot)
    except BaseException:
        if metadata(PENDING):
            try:
                recover()
            except BaseException as exc:
                raise RuntimeError("Rollback incomplete. Use ./greeter/deploy.sh --recover from a TTY") from exc
        raise
    finally:
        if metadata(work):
            shutil.rmtree(work)
    try:
        sync_dir(STORE)
    except OSError as exc:
        raise RuntimeError(f"Pair committed, backup durability uncertain. Check {STORE / slot}") from exc
    print(f"Backup: {STORE / slot}\nUndo: ./greeter/deploy.sh --rollback {slot}")
    return slot


def checked_state(plan):
    current, _ = inspect()
    require(current["before"] == plan["before"] and
            all(current["paths"].get(k) == v for k, v in plan["paths"].items()),
            "Greeter or Polkit changed after review. Preview again.")
    return current["before"]


def apply(plan, files):
    action = plan["action"]
    if action in ("history", "recover"):
        # A partial pair is expected here. Check ancestors but never rely
        # on reading either live file through an unverified directory.
        for path in parents():
            if metadata(path):
                trusted(path)
        if not metadata(STORE):
            print("No Greeter backups.")
            return
        trusted(STORE, private=True)
        if action == "recover":
            return recover()
        if metadata(PENDING):
            print("Interrupted deployment. Run ./greeter/deploy.sh --recover")
        backups = [path for path in STORE.iterdir() if SLOT.fullmatch(path.name)]
        for path in sorted(backups, key=lambda p: p.lstat().st_mtime_ns, reverse=True):
            saved = read_journal(path)
            stamp = datetime.fromtimestamp(path.lstat().st_mtime, timezone.utc).isoformat(timespec="seconds")
            print(stamp, path.name, saved["before"]["version"], "->", saved["after"]["version"])
        return

    if action == "rollback":
        require(SLOT.fullmatch(plan["slot"]), "Invalid backup name")
        before = inspect()[0]["before"]
        backup = STORE / plan["slot"]
        journal = read_journal(backup)
        require(journal["after"] == before, "This backup does not match the current installation")
        previous, files, _ = backup_pair(backup)
        require(previous == journal["before"], "Backup manifest mismatch")
        account = tuple(previous["owner"] or ROOT)
    else:
        before = checked_state(plan)
        account = ROOT
        if action == "verify":
            require(not metadata(PENDING), "Interrupted deployment. Run ./greeter/deploy.sh --recover")
            return
        if action == "install":
            require(files.keys() == FILES | {RULE, MARKER} and hashes(files) == plan["payload"],
                    "Source hash mismatch")
        else:
            require(action == "uninstall" and not files, "Unknown deployment operation")
    require(not metadata(PENDING), "Interrupted deployment. Run ./greeter/deploy.sh --recover")
    if before["hashes"] == hashes(files):
        print("Greeter and Polkit already current. No changes.")
        return
    created = []
    try:
        for path in (*parents(), STORE):
            if not metadata(path):
                path.mkdir(mode=0o700)
                created.append(path)
                os.chown(path, *ROOT)
                path.chmod(0o700 if path == STORE else 0o755)
                sync_dir(path.parent)
            trusted(path, private=path == STORE)
        require(STORE.stat().st_dev == POLKIT.parent.stat().st_dev,
                "Greeter and Polkit must share a filesystem for atomic exchange")
        return transact(before, files, account)
    except BaseException:
        for path in reversed(created):
            try:
                path.rmdir()  # only our own empty parents
            except OSError:
                break
        raise


def worker():
    require(os.geteuid() == ROOT[0], "Greeter worker requires sudo")
    os.umask(0o077)
    request = sys.stdin.buffer.read()
    require(sha(request) == sys.argv[3], "Request changed in transit")
    plan, payload = json.loads(request)
    files = {name: base64.b64decode(data, validate=True) for name, data in payload.items()}
    trusted(ETC)
    # Serialize through an existing trusted inode, including on first install.
    lock = os.open(ETC, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        for sig in (signal.SIGTERM, signal.SIGHUP):
            signal.signal(sig, signal.default_int_handler)
        apply(plan, files)
    finally:
        os.close(lock)


# sudo never opens a script or payload path in the user's checkout. Use the
# system interpreter without site packages, PYTHONPATH, cwd or user imports.
BOOTSTRAP = """
import hashlib, sys
source = sys.stdin.buffer.read(int(sys.argv[1]))
if hashlib.sha256(source).hexdigest() != sys.argv[2]:
    sys.exit('Greeter worker changed in transit')
exec(compile(source, '<fenestra-greeter>', 'exec'), {'__name__': 'worker'})
"""


def main(action, expected, slot):
    src = Path(__file__).absolute().parent
    require(not src.is_symlink(), "Linked Greeter source directory")
    engine = read_file(src / "deployment.py")
    plan = {"action": "install" if action in ("plan", "verify") else action, "slot": slot,
            "engine": sha(engine), "launcher": sha(read_file(src / "deploy.sh"))}
    files = {}
    if action in ("plan", "verify", "install", "uninstall"):
        state, deferred = inspect(preview=True)
        plan.update(state)
        if action != "uninstall":
            files = sources(src)
            files[MARKER] = manifest(hashes(files))
            plan["payload"] = hashes(files)
        digest = sha(encode(plan))
        require(not expected or expected == digest, "Greeter plan changed after review. Preview again.")
        if action == "plan":
            preview_install(state, files, deferred, digest)
            return
        if action == "verify":
            # Resolve a hidden rule before a combined plan can change the
            # desktop or install packages. Never escalate during dry-run.
            require(expected, "Missing reviewed Greeter digest")
            if not deferred:
                return
            plan["action"] = "verify"
            files = {}
    elif action == "rollback":
        require(SLOT.fullmatch(slot), "Invalid backup name")
    else:
        require(action in ("recover", "history"), "Unknown Greeter action")
    request = encode([plan, {name: base64.b64encode(data).decode() for name, data in files.items()}])
    command = ["sudo", "--", "/usr/bin/python3", "-I", "-B", "-S", "-c", BOOTSTRAP,
               str(len(engine)), sha(engine), sha(request)]
    sys.exit(subprocess.run(command, input=engine + request).returncode)


if __name__ in ("__main__", "worker"):
    try:
        if __name__ == "worker":
            worker()
        else:
            main(*sys.argv[1:])
    except KeyboardInterrupt:
        sys.exit("Interrupted. Check ./greeter/deploy.sh --history before retrying.")
    except (OSError, ValueError, TypeError, KeyError, RuntimeError) as error:
        sys.exit(f"Conflict: {error}")
